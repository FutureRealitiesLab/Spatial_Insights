extends RefCounted
## Darstellungsmodul fuer Neuronen (Magics N3m<k> und N3a<k>), von scene_view.gd genutzt.
##
## N3m<k>  Meshes vieler Neuronen in einem Frame (einmal gesendet, z. B. aus MICrONS).
##         dims = [Punkte, Dreiecke, Neuronen]. Payload: float32 Punkte [nv x 3]
##         (Box-Einheiten), int8 Normalen [nv x 4], float32 Neuronen-Index [nv],
##         uint32 Dreiecke [nf x 3].
## N3a<k>  Aktivitaet je Neuron. dims = [Schritte T, Neuronen N], info.fps.
##         Payload uint8 [T x N], zeitschrittweise. T = 1: Live-Wert (z. B. aus MATLAB),
##         T > 1: Zeitreihe, die jede Instanz selbst abspielt (Zeit siehe frame_at()).
## N2v<k>  Film zur Zeitreihe (z. B. was die Maus sah). dims = [Bytes, Breite, Hoehe],
##         Payload: Ogg-Theora-Datei. Die Box ist die Leinwand: x und z spannen das Bild
##         auf, y ist die Lage (Blick in Richtung +y). Zeit 0 = Schritt 0 von N3a<k>.
## N3s<k>  Synapsen als Kugeln. dims = [Synapsen S, Neuronen N, Radius in mm].
##         Payload: float32 Positionen [S x 3] (Box-Einheiten), float32 sendende Zelle [S],
##         float32 empfangende Zelle [S] (Indizes wie in N3m<k>). Leuchten mit N3a<k>.
## Mesh, Aktivitaet und Film mit gleicher Ziffer k gehoeren zusammen, die Reihenfolge der
## Ankunft ist egal.

const SHADER := preload("res://neuron.gdshader")
const SYNAPSE_SHADER := preload("res://synapse.gdshader")
## Groesste Texturkante (GLES3 garantiert weniger, Brillen und PCs koennen 16384).
const MAX_TEX := 16384


## Baut das Mesh der Ebene. Gibt false bei falscher Payload-Groesse zurueck.
static func build_mesh(layer: Dictionary, info: Dictionary, payload: PackedByteArray) -> bool:
	var nv: int = info.dims[0]
	var nf: int = info.dims[1]
	if payload.size() != nv * 20 + nf * 12:
		return false
	var o := 0
	var points := payload.slice(o, o + nv * 12).to_float32_array()
	o += nv * 12
	var normals := payload.slice(o, o + nv * 4)
	o += nv * 4
	var neuron := payload.slice(o, o + nv * 4).to_float32_array()
	o += nv * 4
	var indices := payload.slice(o, o + nf * 12).to_int32_array()

	var verts := PackedVector3Array()
	verts.resize(nv)
	var norms := PackedVector3Array()
	norms.resize(nv)
	for i in nv:
		verts[i] = Vector3(points[3 * i], points[3 * i + 1], points[3 * i + 2])
		norms[i] = Vector3(normals.decode_s8(4 * i), normals.decode_s8(4 * i + 1),
				normals.decode_s8(4 * i + 2)).normalized()
	# Godot dreht Dreiecke im Uhrzeigersinn nach vorn, die Daten sind gegen den Uhrzeigersinn.
	for t in nf:
		var a := indices[3 * t + 1]
		indices[3 * t + 1] = indices[3 * t + 2]
		indices[3 * t + 2] = a

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_CUSTOM0] = neuron
	arrays[Mesh.ARRAY_INDEX] = indices
	var flags := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)

	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mesh.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.root.add_child(inst)
	layer.neuron_inst = inst
	layer.mats.append(mat)
	layer.neuron_mat = mat
	layer.neurons = int(info.dims[2])
	return true


## Legt die Aktivitaet als Textur an (bzw. aktualisiert sie bei gleicher Form).
static func set_activity(layer: Dictionary, info: Dictionary, payload: PackedByteArray) -> bool:
	var steps: int = info.dims[0]
	var neurons: int = info.dims[1]
	if payload.size() != steps * neurons or neurons > MAX_TEX:
		return false
	var rows := mini(steps, MAX_TEX)
	var blocks := ceili(float(steps) / rows)
	if blocks * neurons > MAX_TEX:
		push_warning("N3a: %d x %d Werte passen nicht in eine Textur." % [steps, neurons])
		return false
	var img: Image
	if blocks == 1:
		img = Image.create_from_data(neurons, steps, false, Image.FORMAT_R8, payload)
	else:
		# Lange Zeitreihen: Bloecke von `rows` Schritten nebeneinander.
		var data := PackedByteArray()
		data.resize(blocks * neurons * rows)
		for f in steps:
			var b := f / rows
			var dst := (f - b * rows) * blocks * neurons + b * neurons
			for i in neurons:
				data[dst + i] = payload[f * neurons + i]
		img = Image.create_from_data(blocks * neurons, rows, false, Image.FORMAT_R8, data)
	var tex: ImageTexture = layer.get("act_tex")
	if tex != null and tex.get_width() == img.get_width() and tex.get_height() == img.get_height():
		tex.update(img)
	else:
		tex = ImageTexture.create_from_image(img)
	layer.act_tex = tex
	layer.act = {"tex": tex, "neurons": neurons, "rows": rows, "steps": steps,
			"fps": float(info.get("fps", 0.0))}
	return true


## Synapsen als Kugeln (MultiMesh, ein Zeichenaufruf). Die Indizes der Zellen liegen in den
## Instanzdaten, der Shader liest damit die Aktivitaet der sendenden Zelle.
static func build_synapses(layer: Dictionary, info: Dictionary, payload: PackedByteArray) -> bool:
	var count: int = info.dims[0]
	if payload.size() != count * 20:
		return false
	var pos := payload.slice(0, count * 12).to_float32_array()
	var pre := payload.slice(count * 12, count * 16).to_float32_array()
	var post := payload.slice(count * 16, count * 20).to_float32_array()
	if layer.has("neuron_inst"):
		(layer.neuron_inst as Node).queue_free()
		layer.mats.erase(layer.neuron_mat)
	var ball := SphereMesh.new()
	var radius := maxf(float(info.dims[2]), 1.0) / 1000.0
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var mat := ShaderMaterial.new()
	mat.shader = SYNAPSE_SHADER
	ball.material = mat
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = ball
	multi.instance_count = count
	for i in count:
		multi.set_instance_transform(i, Transform3D(Basis(), Vector3(pos[3 * i], pos[3 * i + 1], pos[3 * i + 2])))
		multi.set_instance_custom_data(i, Color(pre[i], post[i], 0.0, 0.0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = multi
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.root.add_child(inst)
	layer.neuron_inst = inst
	layer.neuron_mat = mat
	layer.mats.append(mat)
	layer.neurons = int(info.dims[1])
	print("[Neuronen] %d Synapsen als Kugeln, Radius %d mm" % [count, int(info.dims[2])])
	return true


## Verbindet die Aktivitaet mit dem Mesh gleicher Ziffer (falls beide da sind).
static func link(mesh_layer: Dictionary, act_layer: Dictionary) -> void:
	if mesh_layer.is_empty() or not mesh_layer.has("neuron_mat"):
		return
	var mat: ShaderMaterial = mesh_layer.neuron_mat
	if act_layer.is_empty() or not act_layer.has("act"):
		mat.set_shader_parameter("act_steps", 0)
		return
	var act: Dictionary = act_layer.act
	if act.neurons != mesh_layer.neurons:
		push_warning("N3a: %d Neuronen, das Mesh hat %d." % [act.neurons, mesh_layer.neurons])
	mat.set_shader_parameter("act_tex", act.tex)
	mat.set_shader_parameter("act_neurons", act.neurons)
	mat.set_shader_parameter("act_rows", act.rows)
	mat.set_shader_parameter("act_steps", act.steps)


## Leinwand mit Film. Die Datei wird unter user:// abgelegt (Godot spielt Theora nur aus
## Dateien), ein unsichtbarer VideoStreamPlayer liefert die Textur.
static func build_video(layer: Dictionary, magic: String, info: Dictionary, payload: PackedByteArray) -> bool:
	if payload.size() != int(info.dims[0]):
		return false
	var path := "user://neuron_video_%s.ogv" % magic[3]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("N2v: %s nicht schreibbar." % path)
		return false
	file.store_buffer(payload)
	file.close()
	if layer.has("video_player"):
		(layer.video_player as Node).queue_free()
		(layer.video_inst as Node).queue_free()
	var stream := VideoStreamTheora.new()
	stream.file = ProjectSettings.globalize_path(path)
	var player := VideoStreamPlayer.new()
	player.stream = stream
	player.volume = 0.0
	player.modulate = Color(1, 1, 1, 0)   # nur die Textur wird gebraucht
	player.size = Vector2(1, 1)
	layer.root.add_child(player)

	var o: Vector3 = layer.o
	var e: Vector3 = layer.e
	var y := o.y + e.y / 2.0
	var verts := PackedVector3Array([Vector3(o.x, y, o.z), Vector3(o.x + e.x, y, o.z),
			Vector3(o.x + e.x, y, o.z + e.z), Vector3(o.x, y, o.z + e.z)])
	var uvs := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = player.get_video_texture()
	mesh.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.root.add_child(inst)
	layer.video_player = player
	layer.video_inst = inst
	layer.video_mat = mat
	return true


## Haelt den Film auf der Abspielzeit (springt bei mehr als 0,3 s Abweichung).
## `duration` > 0: Laenge der Zeitreihe, der Film laeuft dann in derselben Schleife.
static func sync_video(layer: Dictionary, playback: Dictionary, local_start_ms: float, duration: float) -> void:
	var player: VideoStreamPlayer = layer.video_player
	if not player.is_inside_tree():
		return
	if not player.is_playing():
		player.play()
		# Die Textur gibt es erst nach dem Start, das Material neu verbinden.
		(layer.video_mat as StandardMaterial3D).albedo_texture = player.get_video_texture()
	var length := player.get_stream_length()
	var span := duration if duration > 0.0 else length
	var t := seconds_at(playback, local_start_ms)
	if span > 0.0:
		t = fposmod(t, span)
	var playing := bool(playback.get("playing", true))
	if t >= length - 0.05:
		player.paused = true   # Zeitreihe laenger als der Film: letztes Bild stehen lassen
		return
	player.paused = not playing
	if absf(player.stream_position - t) > (0.3 if playing else 0.04):
		player.stream_position = t


## Abspielposition in Sekunden (ohne Schleife) aus dem Abspielzustand.
static func seconds_at(playback: Dictionary, local_start_ms: float) -> float:
	# Ohne Anker (kein Server, der den Zustand vorgibt) ab `local_start_ms` abspielen.
	var anchor: float = float(playback.get("anchor_ms", local_start_ms))
	var pos: float = float(playback.get("pos", 0.0))
	if bool(playback.get("playing", true)):
		pos += (SimulationRelay.server_time_ms() - anchor) / 1000.0 * float(playback.get("speed", 1.0))
	return pos


## Aktueller Zeitschritt (mit Nachkomma) aus dem Abspielzustand.
## playback = {anchor_ms (Serverzeit in ms, SimulationRelay.server_time_ms()), pos (s), speed, playing}; fehlt anchor_ms, heisst das
## lokal ab `local_start_ms` abspielen (z. B. ohne Server).
static func frame_at(playback: Dictionary, act: Dictionary, local_start_ms: float) -> float:
	if act.steps <= 1 or act.fps <= 0.0:
		return 0.0
	return fposmod(seconds_at(playback, local_start_ms) * act.fps, float(act.steps))
