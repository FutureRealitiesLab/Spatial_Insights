extends Node3D

## sketch_tool.gd – Zeichenwerkzeug an einem Controller (nur lokal).
##
## Kugel an der Spitze zeigt die Strichstärke. Trigger zeichnet in der Spielerfarbe, Thumbstick
## links/rechts ändert die Stärke. Berührt der Stab (der Controller-Quader) einen Strich, wird er
## rot, und der Grip löscht ihn (für alle).

## Der Stab ist die Node "ControllerMesh" am Controller (xr_player.tscn). Lage, Neigung und Größe
## kommen von dort: die Kugel sitzt am vorderen Ende, die Berührung prüft entlang der Länge.
const ROD_NODE := "ControllerMesh"
const ROD_SAMPLES := 6
const DEFAULT_ROD_SIZE := Vector3(0.04, 0.04, 0.15)
const TIP_GAP := 0.01        # Abstand der Kugeloberfläche vor dem Stabende (Meter)
const MIN_WIDTH := 0.002
const MAX_WIDTH := 0.05
const WIDTH_RATE := 1.2          # Faktor je Sekunde bei vollem Ausschlag
const STICK_DEADZONE := 0.25

var width: float = 0.01

var _controller: XRController3D
var _rod: MeshInstance3D = null
var _rod_size: Vector3 = DEFAULT_ROD_SIZE
var _tip_base: Vector3 = Vector3.ZERO
var _tip_dir: Vector3 = Vector3(0.0, 0.0, -1.0)
var _player: Node
var _manager: Node
var _stroke_id: int = 0
var _hover_id: int = 0
var _stick: Vector2 = Vector2.ZERO
var _shown_mm: int = -1
var _sphere: MeshInstance3D
var _material := StandardMaterial3D.new()
var _label := Label3D.new()


func setup(controller: XRController3D, player: Node, manager: Node) -> void:
	_controller = controller
	_player = player
	_manager = manager
	_rod = controller.get_node_or_null(ROD_NODE) as MeshInstance3D
	if _rod != null and _rod.mesh is BoxMesh:
		_rod_size = (_rod.mesh as BoxMesh).size
	# Kugel vor dem vorderen Ende des Stabs (-Z), in Richtung des Stabs, sonst vor dem Griffpunkt
	if _rod != null:
		_tip_base = _rod.transform * Vector3(0.0, 0.0, -_rod_size.z * 0.5)
		_tip_dir = (_rod.transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	else:
		_tip_base = Vector3(0.0, 0.0, -0.10)
		_tip_dir = Vector3(0.0, 0.0, -1.0)
	controller.button_pressed.connect(_on_pressed)
	controller.button_released.connect(_on_released)
	controller.input_vector2_changed.connect(_on_vector)

	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 8
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sphere = MeshInstance3D.new()
	_sphere.mesh = mesh
	_sphere.material_override = _material
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sphere)

	_label.text = "press grip button for delete"
	_label.font_size = 28
	_label.pixel_size = 0.0005
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.render_priority = 9
	_label.outline_modulate = Color(0, 0, 0)
	_label.modulate = Color(1.0, 0.4, 0.4)
	_label.visible = false
	add_child(_label)
	_update_width_view()


func _my_color() -> Color:
	var id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	return GameState.get_color_for_id(id)


func _process(delta: float) -> void:
	if not _controller.get_is_active():
		_sphere.visible = false
		return
	_sphere.visible = true
	if absf(_stick.x) > STICK_DEADZONE:
		width = clampf(width * exp(_stick.x * WIDTH_RATE * delta), MIN_WIDTH, MAX_WIDTH)
		_update_width_view()
	var c := _my_color()
	_material.albedo_color = Color(c.r, c.g, c.b, 0.8)

	var tip := global_position
	if _stroke_id != 0:
		_manager.add_local(_stroke_id, tip, width)
		_set_hover(0)
	else:
		_set_hover(_rod_hit())


## Strich, den der Stab gerade berührt, sonst 0.
func _rod_hit() -> int:
	if _rod == null:
		return _manager.query(global_position, width * 0.5)
	var radius := maxf(_rod_size.x, _rod_size.y) * 0.5
	for k in range(ROD_SAMPLES):
		var z := lerpf(-_rod_size.z * 0.5, _rod_size.z * 0.5, float(k) / (ROD_SAMPLES - 1))
		var id: int = _manager.query(_rod.global_transform * Vector3(0.0, 0.0, z), radius)
		if id != 0:
			return id
	return 0


func _update_width_view() -> void:
	_sphere.scale = Vector3.ONE * width
	# Kugelmitte: Radius plus Abstand vor dem Stabende, damit sie nie in den Stab ragt
	position = _tip_base + _tip_dir * (width * 0.5 + TIP_GAP)
	_label.position = Vector3(0.0, width * 0.5 + 0.035, 0.0)
	var mm := roundi(width * 1000.0)
	if mm != _shown_mm and _player != null and _player.has_method("set_hud_field"):
		_shown_mm = mm
		_player.set_hud_field("brush", "%dmm" % mm)   # Feld BRUSH im Controller-Interface


func _set_hover(id: int) -> void:
	if id == _hover_id:
		return
	if _hover_id != 0:
		_manager.set_highlight(_hover_id, false)
	_hover_id = id
	if _hover_id != 0:
		_manager.set_highlight(_hover_id, true)
	_label.visible = _hover_id != 0


func _on_pressed(button_name: String) -> void:
	if button_name == "trigger_click" and _stroke_id == 0:
		_set_hover(0)
		_stroke_id = _manager.begin_local(global_position, _my_color(), width)
	elif button_name == "grip_click" and _hover_id != 0:
		var id := _hover_id
		_set_hover(0)
		_manager.request_delete(id)
		_controller.trigger_haptic_pulse("haptic", 0.0, 0.6, 0.1, 0.0)


func _on_released(button_name: String) -> void:
	if button_name == "trigger_click" and _stroke_id != 0:
		_manager.end_local(_stroke_id)
		_stroke_id = 0


func _on_vector(_action: String, value: Vector2) -> void:
	_stick = value


func _exit_tree() -> void:
	if _stroke_id != 0 and is_instance_valid(_manager):
		_manager.end_local(_stroke_id)
	if _hover_id != 0 and is_instance_valid(_manager):
		_manager.set_highlight(_hover_id, false)
