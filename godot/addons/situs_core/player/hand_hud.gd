extends Label3D

## hand_hud.gd – Kleines HUD an einem Controller, nur für den eigenen Spieler.
##
## Der XR-Spieler hängt an jeden Controller eines, beide zeigen dasselbe. Das HUD liegt unter dem
## Controller, die Zeilen laufen entlang seiner Längsachse (Textoberkante zeigt zur rechten
## Controllerseite). Man sieht es, wenn man den Controller seitlich dreht und von unten darauf blickt.
## Einträge: set_entry("schluessel", "Text"), rote Warnzeile darunter: set_warning("Text").

## Abstand unter dem Controller (Meter, lokal: -Y ist unten)
@export var hud_offset: Vector3 = Vector3(0.0, -0.045, -0.02)
## Zusätzliche Drehung in Grad, zum Einstellen auf der Brille
@export var extra_rotation_deg: Vector3 = Vector3.ZERO

## Schlüssel → Text, in der Reihenfolge des ersten Setzens angezeigt
var _entries: Dictionary = {}
var _warning: Label3D = null


func _ready() -> void:
	_style(self, Color.WHITE)
	# Text liegt unter dem Controller: Leserichtung entlang -Z (nach vorn), Blickseite nach unten.
	var b := Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0))
	b = b * Basis.from_euler(extra_rotation_deg * (PI / 180.0))
	transform = Transform3D(b, hud_offset)

	_warning = Label3D.new()
	_style(_warning, Color(1.0, 0.15, 0.15))
	_warning.visible = false
	add_child(_warning)


func _style(label: Label3D, color: Color) -> void:
	label.font_size = 32
	label.pixel_size = 0.0004
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.no_depth_test = true
	label.render_priority = 9
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP


## Setzt oder ändert einen Eintrag; ein leerer Text entfernt ihn.
func set_entry(key: String, value: String) -> void:
	if value.is_empty():
		_entries.erase(key)
	else:
		_entries[key] = value
	text = "\n\n".join(PackedStringArray(_entries.values()))
	_place_warning()


## Rote Warnzeile unter den Einträgen; ein leerer Text blendet sie aus.
func set_warning(value: String) -> void:
	if _warning == null:
		return
	_warning.text = value
	_warning.visible = not value.is_empty()
	_place_warning()


func _place_warning() -> void:
	if _warning == null or not _warning.visible:
		return
	_warning.position = Vector3(0.0, -get_aabb().size.y - 0.012, 0.0)
