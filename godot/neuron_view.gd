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
## Mesh und Aktivitaet mit gleicher Ziffer k gehoeren zusammen, die Reihenfolge der
## Ankunft ist egal.

const SHADER := preload("res://neuron.gdshader")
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


## Aktueller Zeitschritt (mit Nachkomma) aus dem Abspielzustand.
## playback = {anchor_ms (Unix-Zeit in ms), pos (s), speed, playing}; anchor_ms = 0 heisst
## lokal ab `local_start_ms` abspielen (z. B. ohne Server).
static func frame_at(playback: Dictionary, act: Dictionary, local_start_ms: float) -> float:
	if act.steps <= 1 or act.fps <= 0.0:
		return 0.0
	var now_ms := Time.get_unix_time_from_system() * 1000.0
	var anchor: float = float(playback.get("anchor_ms", 0.0))
	var pos: float = float(playback.get("pos", 0.0))
	if anchor <= 0.0:
		anchor = local_start_ms
	if bool(playback.get("playing", true)):
		pos += (now_ms - anchor) / 1000.0 * float(playback.get("speed", 1.0))
	return fposmod(pos * act.fps, float(act.steps))
