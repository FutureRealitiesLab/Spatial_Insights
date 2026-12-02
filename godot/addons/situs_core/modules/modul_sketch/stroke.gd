extends Node3D

## stroke.gd – Ein Strich als Band. Wächst beim Zeichnen: fertige Blöcke (SEAL_POINTS Punkte)
## bleiben unverändert in `_sealed`, nur der Schwanz (`_tail`) wird neu gebaut. Nach finish()
## besteht der Strich aus einer einzigen Fläche (ein Drawcall).

const SEAL_POINTS := 96

var id: int = 0
var owner_id: int = 0
var color: Color = Color.WHITE
var width: float = 0.01
var pts := PackedVector3Array()
var widths := PackedFloat32Array()   # Strichstärke je Punkt
var finished := false
var cells: Dictionary = {}    # Rasterzellen im Trefferindex (Vector3i → true)

var _sealed := MeshInstance3D.new()
var _tail := MeshInstance3D.new()
var _sealed_mesh := ArrayMesh.new()
var _tail_mesh := ArrayMesh.new()
var _sealed_upto: int = 0     # Index des letzten Punktes im versiegelten Teil (Block beginnt dort)


func setup(stroke_id: int, owner: int, stroke_color: Color, stroke_width: float, material: Material) -> void:
	id = stroke_id
	owner_id = owner
	color = stroke_color
	width = stroke_width
	_sealed.mesh = _sealed_mesh
	_tail.mesh = _tail_mesh
	for mi: MeshInstance3D in [_sealed, _tail]:
		mi.material_override = material
		mi.extra_cull_margin = 0.5   # Band liegt erst im Shader an seiner Stelle
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func set_material(material: Material) -> void:
	_sealed.material_override = material
	_tail.material_override = material


## Hängt Punkte an und baut den Schwanz neu.
func add_points(new_points: PackedVector3Array, new_widths: PackedFloat32Array) -> void:
	pts.append_array(new_points)
	widths.append_array(new_widths)
	if finished:
		return
	_rebuild_tail()


func finish() -> void:
	if finished:
		return
	finished = true
	_tail_mesh.clear_surfaces()
	_sealed_mesh.clear_surfaces()
	if pts.size() >= 1:
		var arrays := _build(0, pts.size() - 1)
		if not arrays.is_empty():
			_sealed_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _rebuild_tail() -> void:
	var n := pts.size()
	if n - 1 - _sealed_upto >= SEAL_POINTS:
		var arrays := _build(_sealed_upto, _sealed_upto + SEAL_POINTS)
		if not arrays.is_empty():
			_sealed_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_sealed_upto += SEAL_POINTS
	_tail_mesh.clear_surfaces()
	var tail := _build(_sealed_upto, n - 1)
	if not tail.is_empty():
		_tail_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tail)


## Dreiecksband für die Punkte a..b (einschließlich). Ein einzelner Punkt wird als kurzes Band
## entlang der x-Achse gezeichnet (Punkt/Klick).
func _build(a: int, b: int) -> Array:
	var count := pts.size()
	if b < a or count == 0:
		return []
	var p0 := a
	var p1 := b
	if p1 == p0:
		# Einzelpunkt: zwei Punkte mit Mini-Abstand
		p1 = p0
	var n := p1 - p0 + 1
	var single := n == 1
	if single:
		n = 2
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	verts.resize(n * 2)
	norms.resize(n * 2)
	uvs.resize(n * 2)
	var prev_t := Vector3.RIGHT
	for k in range(n):
		var i := p0 + k
		var pos: Vector3 = pts[clampi(i, 0, count - 1)]
		var t := Vector3.ZERO
		if single:
			pos = pts[p0] + Vector3(0.0005 * (k * 2 - 1), 0, 0)
			t = Vector3.RIGHT
		else:
			t = pts[mini(i + 1, count - 1)] - pts[maxi(i - 1, 0)]
		if t.length_squared() < 1e-10:
			t = prev_t
		else:
			t = t.normalized()
		prev_t = t
		verts[k * 2] = pos
		verts[k * 2 + 1] = pos
		norms[k * 2] = t
		norms[k * 2 + 1] = t
		var w: float = widths[clampi(i, 0, count - 1)]
		uvs[k * 2] = Vector2(-1.0, w)
		uvs[k * 2 + 1] = Vector2(1.0, w)
	for k in range(n - 1):
		var v := k * 2
		idx.append_array(PackedInt32Array([v, v + 1, v + 2, v + 1, v + 3, v + 2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays
