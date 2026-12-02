extends PanelContainer
## Raum-Menue am Server: verschiebt und dreht Boden, Rahmen und alle Daten darin (der Raum
## nimmt die Simulation mit). X, Y, Z in Metern und die Drehung um Y in Grad, je mit - und +
## und einem Zahlenfeld. Aenderungen gehen als Signal an die Szene, die sie ueber
## SimulationRelay an alle Clients verteilt.

signal changed(offset: Vector3, yaw_deg: float)

const MOVE_STEP := 0.1
const YAW_STEP := 5.0

var _fields: Array[SpinBox] = []   # x, y, z, yaw


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.09, 0.12, 0.96)
	style.set_content_margin_all(10.0)
	style.set_corner_radius_all(6)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "Room transform (floor, frame and data)"
	box.add_child(title)
	_row(box, "X (m)", MOVE_STEP, -50.0, 50.0)
	_row(box, "Y (m)", MOVE_STEP, -50.0, 50.0)
	_row(box, "Z (m)", MOVE_STEP, -50.0, 50.0)
	_row(box, "Yaw (deg)", YAW_STEP, -360.0, 360.0)
	var reset := Button.new()
	reset.text = "Reset"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(func() -> void:
		for field: SpinBox in _fields:
			field.set_value_no_signal(0.0)
		_emit())
	box.add_child(reset)


func _row(parent: Control, label: String, step: float, low: float, high: float) -> void:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = label
	name_label.custom_minimum_size = Vector2(80.0, 0.0)
	row.add_child(name_label)
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = 0.01
	field.custom_minimum_size = Vector2(110.0, 0.0)
	field.value_changed.connect(func(_v: float) -> void: _emit())
	var minus := _step_button("-", field, -step)
	var plus := _step_button("+", field, step)
	row.add_child(minus)
	row.add_child(field)
	row.add_child(plus)
	parent.add_child(row)
	_fields.append(field)


func _step_button(text: String, field: SpinBox, delta: float) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(36.0, 0.0)
	button.pressed.connect(func() -> void: field.value = field.value + delta)
	return button


func _emit() -> void:
	changed.emit(Vector3(_fields[0].value, _fields[1].value, _fields[2].value), _fields[3].value)


## Werte vom Server uebernehmen, ohne ein Signal auszuloesen.
func show_values(offset: Vector3, yaw_deg: float) -> void:
	if _fields.is_empty():
		return
	_fields[0].set_value_no_signal(offset.x)
	_fields[1].set_value_no_signal(offset.y)
	_fields[2].set_value_no_signal(offset.z)
	_fields[3].set_value_no_signal(yaw_deg)
