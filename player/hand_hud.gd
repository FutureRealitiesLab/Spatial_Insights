@tool
extends Node3D

## hand_hud.gd – Interface an einem Controller, nur für den eigenen Spieler.
##
## Reiner Text mit Rahmen aus Box-Drawing-Zeichen auf einem festen Zeichenraster (monospaced).
## Jede Information hat ihr Feld (Zeile, Spalte, Breite), nichts verschiebt sich. Der Rahmen ist
## ein Label3D je Zeile, Werte, Farben und Fettes liegen als eigene Label3D darüber.
##
## Lage: Der Node "Hud" in xr_player.tscn (je Hand) liegt mit seinem Ursprung am oberen Ende der
## Linie entlang des Stabs. Das Panel klappt von der Linie weg auf (grow_left für die rechte Hand),
## sobald es zum Kopf zeigt. Lage und Drehung im 3D-Editor, die Vorschau zeigt Beispieldaten.
## Plan und Layout: docs/plan_controller_hud.md.

## Zustand eines Schalters: an (blau), aus, gesperrt, abgeschaltet (grau)
enum Toggle { OFF, ON, BLOCKED, DISABLED }

const COLS := 41      # Zeichen je Zeile mit Rahmen
const ROWS := 15
const INNER := COLS - 2
const HALF := 19      # Breite einer Hälfte, Mitteltrenner auf Spalte 20

const C_FRAME := Color(0.78, 0.80, 0.83)
const C_TEXT := Color(0.97, 0.97, 0.97)
const C_DIM := Color(0.50, 0.52, 0.56)
const C_BLUE := Color(0.35, 0.62, 1.0)
const C_RED := Color(1.0, 0.30, 0.27)

const BAR_CELLS := 9          # Haltebalken: ▕ + 9 Zellen + ▏ = 11 Zeichen wie "hold [Grip]"
const MESSAGE_TIME := 4.0     # normale Meldungen im Display (Sekunden)
const CONSOLE_LINES := 2
const SERVER_SLOTS := 4
const FONT_NAMES := ["Cascadia Mono", "JetBrains Mono", "DejaVu Sans Mono", "Consolas",
		"Droid Sans Mono", "Noto Sans Mono", "monospace"]

## Felder: Zeile, Spalte, Breite in Zeichen
const FIELDS := {
	"fps": [0, 31, 7],
	"icon0": [1, 4, 1], "line0": [1, 6, 33],
	"icon1": [2, 4, 1], "line1": [2, 6, 33],
	"status": [4, 10, 9],
	"magic_tag": [4, 22, 6], "magic": [4, 29, 11],
	"swatch": [6, 8, 2],
	"brush_tag": [6, 22, 5], "brush": [6, 28, 4], "brush_hint": [6, 33, 7],
	"jump_hint": [8, 13, 11], "jump_ind": [8, 26, 1], "jump_state": [8, 28, 10],
	"passthrough_hint": [9, 13, 11], "passthrough_ind": [9, 26, 1], "passthrough_state": [9, 28, 10],
	"server_hint": [11, 13, 11],
	"slot_mark0": [12, 2, 1], "slot0": [12, 4, 15],
	"slot_mark1": [12, 22, 1], "slot1": [12, 24, 15],
	"slot_mark2": [13, 2, 1], "slot2": [13, 4, 15],
	"slot_mark3": [13, 22, 1], "slot3": [13, 24, 15],
}

@export_group("Layout")
## Schriftgröße in Pixeln (Raster); die Größe im Raum ergibt sich mit pixel_size
@export var font_size: int = 32:
	set(v):
		font_size = v
		_rebuild()
## Meter je Pixel der Schrift
@export var pixel_size: float = 0.00025:
	set(v):
		pixel_size = v
		_rebuild()
## Panel wächst von der Linie nach links (rechte Hand), sonst nach rechts
@export var grow_left: bool = false:
	set(v):
		grow_left = v
		_rebuild()
## Monospace-Schrift mit Box-Drawing-Zeichen; leer = Systemschrift (Cascadia Mono, ...)
@export var font: Font:
	set(v):
		font = v
		_rebuild()
## Hintergrund hinter dem Text (Alpha 0 = aus)
@export var background_color: Color = Color(0.03, 0.04, 0.06, 0.72):
	set(v):
		background_color = v
		_rebuild()
@export var line_color: Color = C_FRAME:
	set(v):
		line_color = v
		_rebuild()

@export_group("Open")
## Aufklappen, wenn die Vorderseite weniger als so viel Grad von der Blickrichtung zum Kopf abweicht
@export_range(0.0, 90.0) var open_angle: float = 35.0
## Zuklappen ab diesem Winkel (größer als open_angle, verhindert Flackern)
@export_range(0.0, 90.0) var close_angle: float = 55.0
## Dauer des Auf- und Zuklappens in Sekunden
@export var open_time: float = 0.5
## Immer offen (Test am PC ohne Handgelenk)
@export var always_open: bool = false

@export_group("Editor")
## Im Editor aufgeklappt zeigen
@export var preview_open: bool = true:
	set(v):
		preview_open = v
		_rebuild()
## Im Editor mit Beispieldaten füllen
@export var preview_sample: bool = true:
	set(v):
		preview_sample = v
		_rebuild()

var _font: Font = null
var _font_bold: Font = null
var _cw: float = 0.0          # Zeichenbreite in Metern
var _lh: float = 0.0          # Zeilenhöhe in Metern
var _panel: Node3D = null     # wird quer zum Stab skaliert (Aufklappen)
var _content: Node3D = null
var _line: MeshInstance3D = null
var _labels: Dictionary = {}  # Feld → Label3D
var _shown: Dictionary = {}   # Feld → [Text, Farbe, fett], übersteht einen Neuaufbau
var _open_p: float = 0.0      # 0 zu, 1 offen
var _open_target: bool = false

# Werte, aus denen mehrere Felder entstehen
var _hints: Dictionary = {"jump": "", "passthrough": "", "server": ""}
var _progress: Dictionary = {"jump": -1.0, "passthrough": -1.0, "server": -1.0}
var _servers: PackedStringArray = []
var _server_current: int = -1
var _warnings: Dictionary = {}    # Schlüssel → Text (rot, bleibt)
var _notes: Dictionary = {}       # Schlüssel → Text (weiß, bleibt)
var _messages: Array = []         # [Text, Restzeit], neueste zuletzt


func _ready() -> void:
	_rebuild()


# ══════════════════════════════════════════════════════════════════
#  API (xr_player.gd reicht die Aufrufe an beide Hände weiter)
# ══════════════════════════════════════════════════════════════════

## Wert in ein Feld: "fps", "status", "magic", "brush" (leer = Feld leer, bei magic und brush
## verschwindet auch die Beschriftung).
func set_field(key: String, value: String) -> void:
	match key:
		"fps":
			_put("fps", ("FPS %3s" % value) if not value.is_empty() else "", C_TEXT)
		"status":
			_put("status", value, C_TEXT)
		"magic":
			_put("magic_tag", "magic:" if not value.is_empty() else "", C_FRAME)
			_put("magic", value, C_TEXT)
		"brush":
			_put("brush_tag", "BRUSH" if not value.is_empty() else "", C_FRAME)
			_put("brush", value, C_TEXT)
			_put("brush_hint", "[Stick]" if not value.is_empty() else "", C_FRAME)
		_:
			if FIELDS.has(key):
				_put(key, value, C_TEXT)


## Farbfläche COLOR in der Spielerfarbe.
func set_color(color: Color) -> void:
	_put("swatch", "██", color)


## Schalter "jump" oder "passthrough": Indikator und Zustandstext.
func set_toggle(key: String, state: Toggle) -> void:
	var on := state == Toggle.ON
	_put(key + "_ind", "●" if on else "○", C_BLUE if on else C_DIM)
	var text: String = ["inactive", "active", "blocked", "disabled"][state]
	_put(key + "_state", text, C_BLUE if on else C_DIM)


## Tastenhinweis eines Schalters oder des Servers, z. B. "hold [X/A]" (leer = kein Hinweis).
func set_hint(key: String, text: String) -> void:
	_hints[key] = text
	_update_hint(key)


## Haltefortschritt 0..1: Der Tastenhinweis wird zum Balken. Negativ = wieder der Hinweis.
func set_progress(key: String, t: float) -> void:
	if is_equal_approx(_progress.get(key, -1.0), t):
		return
	_progress[key] = t
	_update_hint(key)


## Gefundene Server (Name, sonst IP) und Index des verbundenen (-1 = keiner).
func set_servers(names: PackedStringArray, current: int) -> void:
	if names == _servers and current == _server_current:
		return
	_servers = names
	_server_current = current
	_update_servers()


## Meldung ins Display, verschwindet nach MESSAGE_TIME.
func log_message(text: String) -> void:
	if text.is_empty():
		return
	_messages.append([text, MESSAGE_TIME])
	if _messages.size() > CONSOLE_LINES:
		_messages.pop_front()
	_update_console()


## Warnung (rot) ins Display; bleibt, bis sie mit leerem Text entfernt wird.
func set_warning(key: String, text: String) -> void:
	_set_sticky(_warnings, key, text)


## Hinweis (weiß) ins Display, nach den Warnungen; bleibt bis leerer Text.
func set_note(key: String, text: String) -> void:
	_set_sticky(_notes, key, text)


## Früheres HUD (freie Einträge): bekannte Felder setzen, sonst als Meldung zeigen.
func set_entry(key: String, value: String) -> void:
	if key in ["fps", "status", "magic", "brush"]:
		set_field(key, value)
	else:
		log_message(value)


# ══════════════════════════════════════════════════════════════════
#  Laufzeit: Aufklappen und Display
# ══════════════════════════════════════════════════════════════════

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _panel == null:
		return
	_update_open(delta)
	if not _messages.is_empty():
		var changed := false
		for m: Array in _messages:
			m[1] -= delta
		while not _messages.is_empty() and _messages[0][1] <= 0.0:
			_messages.pop_front()
			changed = true
		if changed:
			_update_console()


## Klappt auf, wenn die Vorderseite zum Kopf zeigt (mit Abstand zwischen Auf und Zu).
func _update_open(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if always_open:
		_open_target = true
	elif cam != null:
		var to_cam := cam.global_position - global_position
		if to_cam.length_squared() > 0.000001:
			var facing := global_basis.z.normalized().dot(to_cam.normalized())
			if facing > cos(deg_to_rad(open_angle)):
				_open_target = true
			elif facing < cos(deg_to_rad(close_angle)):
				_open_target = false
	var step := delta / maxf(open_time, 0.01)
	_open_p = move_toward(_open_p, 1.0 if _open_target else 0.0, step)
	_apply_open()


func _apply_open() -> void:
	var s := 1.0 - pow(1.0 - _open_p, 3.0)   # schnell heraus, weich am Ende
	_panel.scale = Vector3(maxf(s, 0.001), 1.0, 1.0)
	_panel.visible = _open_p > 0.0


# ══════════════════════════════════════════════════════════════════
#  Aufbau
# ══════════════════════════════════════════════════════════════════

## Baut Linie, Hintergrund, Rahmen und Felder neu (auch im Editor, dort nicht gespeichert).
func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.has_meta("hand_hud"):
			remove_child(child)
			child.queue_free()
	_labels.clear()
	_make_fonts()
	# Mittlere Zeichenbreite über viele Zeichen (eine einzelne wird auf ganze Pixel gerundet)
	_cw = _font.get_string_size("M".repeat(100), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 100.0 * pixel_size
	_lh = _font.get_height(font_size) * pixel_size
	var width := COLS * _cw
	var height := ROWS * _lh

	_line = MeshInstance3D.new()
	_line.set_meta("hand_hud", true)
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(0.0015, height, 0.0008)
	_line.mesh = line_mesh
	_line.material_override = _flat_material(line_color, 0)
	_line.position = Vector3(0.0, -height * 0.5, 0.0)
	add_child(_line)

	_panel = Node3D.new()
	_panel.set_meta("hand_hud", true)
	add_child(_panel)
	_content = Node3D.new()
	_content.position.x = -width if grow_left else 0.0
	_panel.add_child(_content)

	if background_color.a > 0.0:
		var bg := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(width, height)
		bg.mesh = quad
		bg.material_override = _flat_material(background_color, 0)
		bg.position = Vector3(width * 0.5, -height * 0.5, -0.0005)
		_content.add_child(bg)

	# Rahmen in Stücken ohne Leerzeichen: Godot rundet die Breite von Leerzeichen, ein ganzer
	# Rahmen mit Leerzeichen würde gegenüber dem Raster wandern.
	var rows := _frame_rows()
	for r in rows.size():
		var row: String = rows[r]
		var start := -1
		for c in row.length() + 1:
			var blank := c == row.length() or row[c] == " "
			if blank and start >= 0:
				_make_label(r, start, row.substr(start, c - start), C_FRAME, false)
				start = -1
			elif not blank and start < 0:
				start = c
	for key: String in FIELDS:
		var f: Array = FIELDS[key]
		_labels[key] = _make_label(f[0], f[1], "", C_TEXT, false)

	if Engine.is_editor_hint() and preview_sample:
		_fill_sample()
	elif _shown.is_empty():
		_fill_defaults()
	for key: String in _shown:
		var s: Array = _shown[key]
		_apply(key, s[0], s[1], s[2])
	if Engine.is_editor_hint():
		_open_p = 1.0 if preview_open else 0.0
	_apply_open()


## Rahmen mit festem Text, 15 Zeilen zu 41 Zeichen. Leerräume sind die Felder.
func _frame_rows() -> PackedStringArray:
	var rows := PackedStringArray([
		"┌─ INFO " + "─".repeat(22) + " " + " ".repeat(7) + " ─┐",
		_row(" >"),
		_row(" >"),
		_sep("├", "┬", "┤"),
		_split(" Status:", ""),
		_sep("├", "┼", "┤"),
		_split(" COLOR" + " ".repeat(6) + "[Y/B]", ""),
		_sep("├", "┴", "┤"),
		_row(" SUPER JUMP"),
		_row(" PASSTHRU"),
		_sep("├", "─", "┤"),
		_row(" SERVER" + " ".repeat(17) + "to change"),
		_split("", ""),
		_split("", ""),
		_sep("└", "┴", "┘"),
	])
	for r in rows:
		assert(r.length() == COLS, "hand_hud: Rahmenzeile hat %d statt %d Zeichen: %s" % [r.length(), COLS, r])
	return rows


func _row(text: String) -> String:
	return "│" + text.rpad(INNER) + "│"


func _split(left: String, right: String) -> String:
	return "│" + left.rpad(HALF) + "│" + right.rpad(HALF) + "│"


func _sep(l: String, m: String, r: String) -> String:
	return l + "─".repeat(HALF) + m + "─".repeat(HALF) + r


func _make_label(row: int, col: int, text: String, color: Color, bold: bool) -> Label3D:
	var l := Label3D.new()
	l.font = _font_bold if bold else _font
	l.font_size = font_size
	l.pixel_size = pixel_size
	l.outline_size = 0
	l.double_sided = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.render_priority = 1
	l.modulate = color
	l.text = text
	l.position = Vector3(col * _cw, -row * _lh, 0.0)
	_content.add_child(l)
	return l


func _make_fonts() -> void:
	if font != null:
		_font = font
	else:
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray(FONT_NAMES)
		sys.generate_mipmaps = true
		_font = sys
	var bold := FontVariation.new()
	bold.base_font = _font
	bold.variation_embolden = 0.8
	_font_bold = bold


func _flat_material(color: Color, priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.render_priority = priority
	return m


# ══════════════════════════════════════════════════════════════════
#  Felder füllen
# ══════════════════════════════════════════════════════════════════

## Text in ein Feld (auf die Breite gekürzt), merkt ihn für einen Neuaufbau.
func _put(key: String, text: String, color: Color, bold: bool = false) -> void:
	var width: int = FIELDS[key][2]
	if text.length() > width:
		text = text.left(width - 1) + "…"
	_shown[key] = [text, color, bold]
	_apply(key, text, color, bold)


func _apply(key: String, text: String, color: Color, bold: bool) -> void:
	var l: Label3D = _labels.get(key)
	if l == null:
		return
	if l.text != text:
		l.text = text
	l.modulate = color
	var f := _font_bold if bold else _font
	if l.font != f:
		l.font = f


func _update_hint(key: String) -> void:
	var t: float = _progress.get(key, -1.0)
	if t >= 0.0:
		var filled := clampi(roundi(t * BAR_CELLS), 0, BAR_CELLS)
		_put(key + "_hint", "▕" + "█".repeat(filled) + "░".repeat(BAR_CELLS - filled) + "▏", C_BLUE)
	else:
		_put(key + "_hint", _hints.get(key, ""), C_FRAME)


## 4 Slots: Name, aktueller fett und blau mit ▸. Mehr als 4: letzter Slot "+N more",
## der aktuelle bleibt sichtbar. Keine Server: "searching …".
func _update_servers() -> void:
	var idx: Array = range(_servers.size())
	var more := 0
	if _servers.size() > SERVER_SLOTS:
		idx = range(SERVER_SLOTS - 1)
		if _server_current >= SERVER_SLOTS - 1:
			idx[SERVER_SLOTS - 2] = _server_current
		more = _servers.size() - (SERVER_SLOTS - 1)
	for i in SERVER_SLOTS:
		var mark := "slot_mark%d" % i
		var slot := "slot%d" % i
		if i < idx.size():
			var current: bool = idx[i] == _server_current
			_put(mark, "▸" if current else "", C_BLUE)
			_put(slot, _servers[idx[i]], C_BLUE if current else C_TEXT, current)
		elif i == SERVER_SLOTS - 1 and more > 0:
			_put(mark, "", C_DIM)
			_put(slot, "+%d more" % more, C_DIM)
		elif i == 0 and _servers.is_empty():
			_put(mark, "", C_DIM)
			_put(slot, "searching …", C_DIM)
		else:
			_put(mark, "", C_DIM)
			_put(slot, "·", C_DIM)


func _set_sticky(store: Dictionary, key: String, text: String) -> void:
	if text.is_empty():
		if not store.has(key):
			return
		store.erase(key)
	else:
		if store.get(key, "") == text:
			return
		store[key] = text
	_update_console()


## Zwei Zeilen: zuerst Warnungen (rot, ⚠), dann Hinweise, dann die neuesten Meldungen.
func _update_console() -> void:
	var lines: Array = []
	for k: String in _warnings:
		lines.append([_warnings[k], true])
	for k: String in _notes:
		lines.append([_notes[k], false])
	var free := CONSOLE_LINES - lines.size()
	if free > 0:
		var recent := _messages.slice(maxi(0, _messages.size() - free))
		for m: Array in recent:
			lines.append([m[0], false])
	for i in CONSOLE_LINES:
		if i < lines.size():
			var warn: bool = lines[i][1]
			_put("icon%d" % i, "⚠" if warn else "", C_RED)
			_put("line%d" % i, lines[i][0], C_RED if warn else C_TEXT)
		else:
			_put("icon%d" % i, "", C_TEXT)
			_put("line%d" % i, "", C_TEXT)


func _fill_defaults() -> void:
	set_field("fps", "-")
	set_field("status", "searching")
	set_color(Color.WHITE)
	set_toggle("jump", Toggle.OFF)
	set_toggle("passthrough", Toggle.OFF)
	_update_servers()
	_update_console()


## Beispieldaten für die Vorschau im Editor.
func _fill_sample() -> void:
	_shown.clear()
	set_field("fps", "72")
	set_field("status", "connected")
	set_field("magic", "S3v0 +1")
	set_color(Color(0.95, 0.45, 0.2))
	set_field("brush", "10mm")
	set_hint("jump", "hold [X/A]")
	set_hint("passthrough", "hold [Grip]")
	set_hint("server", "hold [Y/B]")
	set_toggle("jump", Toggle.ON)
	set_toggle("passthrough", Toggle.OFF)
	_progress["passthrough"] = 0.5
	_update_hint("passthrough")
	_progress["passthrough"] = -1.0
	_servers = PackedStringArray(["HTW-Lab", "192.168.100.120", "Studio"])
	_server_current = 0
	_update_servers()
	_warnings = {"jump": "Super Jump: risk of dizziness!"}
	_notes = {"jump": "crouch and jump for super jump"}
	_messages.clear()
	_update_console()
