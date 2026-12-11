# TEMPLATE CORE – nicht verändern
extends XROrigin3D

## xr_player.gd – Lokaler XR-Spieler (Focus Vision / Quest / OpenXR).
##
## Beide Controller gleichwertig:
##   Trigger            → Standalone-Modus aktivieren (nur mit Setting standalone/enabled, ohne Server)
##   Secondary (B / Y)  → nächste Szene (nur im Standalone-Modus)
##   Thumbstick Y       → Vor/Zurück-Bewegung (beide Controller, max-Betrag gewinnt)
##   Thumbstick X       → Links/Rechts-Rotation (beide Controller, max-Betrag gewinnt)


const SitusSettings := preload("res://addons/situs_core/core/situs_settings.gd")
const JumpBoost := preload("res://addons/situs_core/player/jump_boost.gd")
const HandHud := preload("res://addons/situs_core/player/hand_hud.gd")

## Sendeintervall in Sekunden (20 Hz)
const SEND_RATE: float = 0.05

## Bewegungsgeschwindigkeit (m/s) – im Godot-Editor einstellbar
@export var move_speed: float = 1.2

## Rotation via Thumbstick X aktivieren
@export var rotation_enabled: bool = true

## Drehgeschwindigkeit (Grad/s)
@export var rotation_speed: float = 60.0

## Boost-Sprung: Auslöser sind die Sprungtaste (Standard B, nur rechter Controller) oder Hocke
## und Hochspringen. Danach steigt der Spieler wie bei einem Wurf auf die Sprunghöhe, die
## Energie läuft nach oben hin aus, und er sinkt langsam zurück. Höhe und Zeiten: Project Settings → Situs Core → Jump. Während des Flugs sind
## weitere Sprünge gesperrt.
## Hocke: so viel muss der Kopf unter die normale Höhe gehen (Meter)
@export var jump_crouch_drop: float = 0.4
## Mindest-Steiggeschwindigkeit des Kopfes beim Hochspringen (m/s)
@export var jump_speed: float = 1.5
## Pause nach einem Sprung (Sekunden), zusätzlich zur Sperre während des Flugs
@export var jump_cooldown: float = 3.0

var _send_timer: float = 0.0
var _hand_mat: StandardMaterial3D = null     # Spielerfarbe
var _flash_mat: StandardMaterial3D = null    # weißes Aufblitzen bei Tastendruck
var _flash_t: Array = [0.0, 0.0]             # verbleibende Blitzzeit links, rechts
var _flash_on: Array = [false, false]
var _hint: Label3D = null
var _hint_time: float = 0.0
var _boost := JumpBoost.new()      # Höhenverlauf des Boost-Sprungs
var _jump_baseline: float = -1.0   # normale Kopfhöhe (langsam nachgeführt)
var _jump_prev_h: float = 0.0
var _jump_vy: float = 0.0
var _jump_crouched: bool = false
var _jump_crouch_t: float = 0.0
var _jump_crouch_min: float = 0.0
var _jump_cool: float = 0.0
## Super Jump freigeschaltet (Setting jump/requires_activation: erst per Long-Press)
var _jump_unlocked: bool = true
var _huds: Array = []              # kleine HUDs an beiden Controllern (nur lokal), zeigen dasselbe
var _hold_hand: int = -1            # Hand, deren Sprungtaste gerade gehalten wird (-1 = keine)
var _hold_time: float = 0.0
var _srv_hand: int = -1             # Hand, deren Y/B gerade gehalten wird (Serverwechsel)
var _pt_hand: int = -1              # Hand, deren Grip gerade gehalten wird (Passthrough)
var _pt_time: float = 0.0
var _pt_done: bool = false
var _pt_on: bool = false            # Passthrough (durchsichtiger Hintergrund) aktiv
var _pt_envs: Dictionary = {}       # WorldEnvironment → ursprünglicher background_mode
var _pt_scan: float = 0.0
var _pt_msg: String = ""
var _srv_time: float = 0.0
var _srv_done: bool = false         # Wechsel schon ausgelöst: Loslassen ändert die Farbe nicht
var _frame_time: float = 0.0        # geglättete Frame-Dauer für die FPS-Anzeige
var _fps_timer: float = 0.0
var _hand_color: Color = Color(0, 0, 0, 0)
var _status_override: String = ""   # Projektstatus im HUD (z. B. "frozen"), leer = Verbindung
var _status_shown: String = ""
var _stick_l: Vector2 = Vector2.ZERO
var _stick_r: Vector2 = Vector2.ZERO


## Verbindet Controller-Signale, holt die HUD-Schilder aus der Szene und hängt das Zeichenwerkzeug an.
func _ready() -> void:
	$XRCamera3D.make_current()
	if has_node("LeftHand"):
		$LeftHand.button_pressed.connect(_on_button)
		$LeftHand.button_pressed.connect(_on_hand_button)
		$LeftHand.button_pressed.connect(_flash_hand.bind(0))
		$LeftHand.button_pressed.connect(_show_button_info.bind(0))
		$LeftHand.input_vector2_changed.connect(_on_left_stick)
	if has_node("RightHand"):
		$RightHand.button_pressed.connect(_on_button)
		$RightHand.button_pressed.connect(_flash_hand.bind(1))
		$RightHand.button_pressed.connect(_show_button_info.bind(1))
		$RightHand.button_pressed.connect(_on_hand_button)
		$RightHand.input_vector2_changed.connect(_on_right_stick)
	if has_node("LeftHand"):
		$LeftHand.button_released.connect(_on_hand_released.bind(0))
		$LeftHand.button_pressed.connect(_on_jump_hold_start.bind(0))
		$LeftHand.button_pressed.connect(_on_server_hold_start.bind(0))
		$LeftHand.button_pressed.connect(_on_passthrough_hold_start.bind(0))
	if has_node("RightHand"):
		$RightHand.button_released.connect(_on_hand_released.bind(1))
		$RightHand.button_pressed.connect(_on_jump_hold_start.bind(1))
		$RightHand.button_pressed.connect(_on_server_hold_start.bind(1))
		$RightHand.button_pressed.connect(_on_passthrough_hold_start.bind(1))
	_jump_unlocked = not SitusSettings.get_jump_requires_activation()
	for hand_name in ["LeftHand", "RightHand"]:
		if has_node(hand_name):
			# Interface liegt als Node "Hud" in der Szene (xr_player.tscn), dort im 3D-Editor einstellbar
			var hud := get_node_or_null(hand_name + "/Hud")
			if hud == null or not hud.has_method("set_field"):
				hud = HandHud.new()
				hud.grow_left = hand_name == "RightHand"
				get_node(hand_name).add_child(hud)
			_huds.append(hud)
	for hud in _huds:
		hud.set_hint("passthrough", "hold [Grip]")
		hud.set_hint("server", "hold [Y/B]")
	NetworkManager.servers_changed.connect(_update_server_hud)
	NetworkManager.client_connected.connect(_update_server_hud)
	_update_server_hud()
	_update_status_hud()
	_update_passthrough_hud()
	var sketch := get_node_or_null("/root/SketchManager")   # optionales Modul modul_sketch
	if sketch != null:
		for hand_name in ["LeftHand", "RightHand"]:
			if has_node(hand_name):
				sketch.attach_hand(get_node(hand_name), self)
	_update_jump_hud()


# ══════════════════════════════════════════════════════════════════
#  Interface an den Controllern (hand_hud.gd, beide Hände zeigen dasselbe)
# ══════════════════════════════════════════════════════════════════

## Feld setzen: "magic" (Projekt), "brush" (modul_sketch). Leer = Feld leer.
func set_hud_field(key: String, text: String) -> void:
	for hud in _huds:
		hud.set_field(key, text)


## Meldung ins Display (verschwindet nach 4 s).
func hud_log(text: String) -> void:
	for hud in _huds:
		hud.log_message(text)


## Warnung (rot) ins Display, bleibt bis leerer Text.
func set_hud_warning(key: String, text: String) -> void:
	for hud in _huds:
		hud.set_warning(key, text)


## Hinweis (weiß) ins Display nach den Warnungen, bleibt bis leerer Text.
func set_hud_note(key: String, text: String) -> void:
	for hud in _huds:
		hud.set_note(key, text)


## Status vom Projekt (z. B. "frozen"); leer = wieder der Verbindungsstatus.
func set_hud_status(text: String) -> void:
	_status_override = text
	_update_status_hud()


## Alt (freie Einträge): bekannte Felder setzen, anderes als Meldung. Neu: set_hud_field.
func set_hud_entry(key: String, text: String) -> void:
	for hud in _huds:
		hud.set_entry(key, text)


## Status im HUD: Projektstatus, sonst connected, searching, offline (solo = Standalone).
## Übergänge erscheinen als Meldung im Display.
func _update_status_hud() -> void:
	var connected := NetworkManager.client_connected_flag
	var s := _status_override
	if s.is_empty():
		if connected:
			s = "connected"
		elif SceneManager.standalone_mode:
			s = "solo"
		elif SitusSettings.get_discovery() or NetworkManager.searching:
			s = "searching"
		else:
			s = "offline"
	if s == _status_shown:
		return
	var was_connected := _status_shown == "connected"
	if _status_override.is_empty() and s == "connected" and not _status_shown.is_empty():
		hud_log("connected: %s" % _current_server_label())
	elif was_connected and not connected:
		hud_log("connection lost")
	_status_shown = s
	set_hud_field("status", s)


## Name des verbundenen Servers, ohne Namen die IP.
func _current_server_label() -> String:
	for srv: Dictionary in NetworkManager.server_list():
		if srv.ip == NetworkManager.server_ip:
			return srv.ip if str(srv.name).is_empty() else str(srv.name)
	return NetworkManager.server_ip


## Geglättete Bildrate im HUD (gleitender Mittelwert über etwa eine halbe Sekunde).
func _update_fps(delta: float) -> void:
	if delta <= 0.0:
		return
	_frame_time = delta if _frame_time <= 0.0 else lerpf(_frame_time, delta, 1.0 - exp(-delta / 0.5))
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.25
		set_hud_field("fps", str(roundi(1.0 / _frame_time)))
		_update_status_hud()


## Trigger ohne Server aktiviert den Standalone-Modus, Y/B schaltet dort die Szene weiter.
func _on_button(button_name: String) -> void:
	# Standalone nur per Trigger und ohne Server-Verbindung (nicht schon beim Auflegen eines Daumens)
	if button_name == "trigger_click" and SitusSettings.get_standalone_enabled() \
			and not NetworkManager.client_connected_flag and not SceneManager.standalone_mode:
		SceneManager.activate_standalone()
	# Secondary Button (B/Y) → nächste Szene (nur im Standalone-Modus; im Multiplayer steuert der Server)
	if button_name == "by_button" and SceneManager.standalone_mode:
		SceneManager.advance_scene()


## Die Sprungtaste löst keinen Sprung mehr aus, sie schaltet den Super Jump nur frei (siehe
## _on_jump_hold_start). Gesprungen wird körperlich (Hocke, Hochspringen).
## Y/B (by_touch): kurz antippen würfelt die Spielerfarbe neu, lange halten wechselt den Server
## (siehe _on_server_hold_start, _on_hand_released, _update_server_hold).
func _on_hand_button(_button_name: String) -> void:
	pass   # Farbe wird erst beim Loslassen gewürfelt, damit langes Halten sie nicht ändert


## Y/B gedrückt: die Haltezeit für den Serverwechsel beginnt.
func _on_server_hold_start(button_name: String, hand_index: int) -> void:
	if button_name != "by_touch":
		return
	_srv_hand = hand_index
	_srv_time = 0.0
	_srv_done = false


## Zählt die Haltezeit von Y/B hoch. Bei Erreichen wechselt der Client zum nächsten Server
## (mit Haptik). Gibt es nur einen Server, passiert nichts und das Loslassen gilt als Tippen.
func _update_server_hold(delta: float) -> void:
	if _srv_hand < 0 or _srv_done:
		return
	_srv_time += delta
	if _srv_time >= SitusSettings.get_jump_hold() and NetworkManager.server_list().size() > 1:
		_srv_done = true
		var ctrl := get_node_or_null("LeftHand" if _srv_hand == 0 else "RightHand") as XRController3D
		if ctrl != null:
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.7, 0.2, 0.0)
		hud_log("switching server …")
		NetworkManager.switch_to_next_server()
	_update_server_hud()


## Server-Slots im HUD: Name (sonst IP), der verbundene hervorgehoben. Während Y/B gehalten
## wird, zeigt die Kopfzeile den Haltebalken statt "hold [Y/B]".
func _update_server_hud() -> void:
	if _huds.is_empty():
		return
	var list: Array = NetworkManager.server_list()
	var names := PackedStringArray()
	var current := -1
	for i in list.size():
		var srv: Dictionary = list[i]
		names.append(srv.ip if str(srv.name).is_empty() else str(srv.name))
		if srv.ip == NetworkManager.server_ip and NetworkManager.client_connected_flag:
			current = i
	var t := -1.0
	if _srv_hand >= 0 and not _srv_done and _srv_time > 0.25 and list.size() > 1:
		t = clampf(_srv_time / SitusSettings.get_jump_hold(), 0.0, 1.0)
	for hud in _huds:
		hud.set_servers(names, current)
		hud.set_progress("server", t)


## Long-Press-Logik: lange halten schaltet den Super Jump ein oder aus.
func _on_jump_hold_start(button_name: String, hand_index: int) -> void:
	if button_name != SitusSettings.get_jump_button() or not SitusSettings.get_jump_requires_activation():
		return
	_hold_hand = hand_index
	_hold_time = 0.0


## Sprungtaste losgelassen: Long-Press endet, HUD zurücksetzen.
func _on_hand_released(button_name: String, hand_index: int) -> void:
	if button_name == "grip_click" and hand_index == _pt_hand:
		_pt_hand = -1
		_update_passthrough_hud()
	if button_name == "by_touch" and hand_index == _srv_hand:
		# Kurz getippt (kein Serverwechsel ausgelöst): neue Spielerfarbe
		if not _srv_done:
			NetworkManager.request_random_color()
		_srv_hand = -1
		_update_server_hud()
		return
	if button_name != SitusSettings.get_jump_button() or hand_index != _hold_hand:
		return
	_hold_hand = -1
	_update_jump_hud()


## Zählt die Haltezeit der Sprungtaste hoch und schaltet Super Jump bei Erreichen ein oder aus.
func _update_jump_hold(delta: float) -> void:
	if _hold_hand < 0:
		return
	_hold_time += delta
	if _hold_time >= SitusSettings.get_jump_hold():
		_jump_unlocked = not _jump_unlocked
		_jump_crouched = false
		var ctrl := get_node_or_null("LeftHand" if _hold_hand == 0 else "RightHand") as XRController3D
		if ctrl != null:
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.7, 0.2, 0.0)
		_hold_hand = -1   # verbraucht: das Loslassen springt nicht
	_update_jump_hud()


## Super Jump im HUD: Zustand (active, inactive, blocked bei Passthrough, disabled), Tastenhinweis
## bzw. Haltebalken, und solange er an ist Warnung und Hinweis im Display.
func _update_jump_hud() -> void:
	if _huds.is_empty():
		return
	var enabled := SitusSettings.get_jump_enabled()
	var button := SitusSettings.get_jump_button()
	if button.begins_with("by_"):
		button = "Y/B"
	elif button.begins_with("ax_"):
		button = "X/A"
	var hint := "hold [%s]" % button if enabled and SitusSettings.get_jump_requires_activation() else ""
	var state: HandHud.Toggle = HandHud.Toggle.ON if _jump_unlocked else HandHud.Toggle.OFF
	if not enabled:
		state = HandHud.Toggle.DISABLED
	elif _pt_on:
		state = HandHud.Toggle.BLOCKED   # im durchsichtigen Raum nicht springen
	# Haltebalken, sobald klar ist, dass es kein kurzes Tippen ist
	var t := -1.0
	if _hold_hand >= 0 and _hold_time > 0.25:
		t = clampf(_hold_time / SitusSettings.get_jump_hold(), 0.0, 1.0)
	var active := state == HandHud.Toggle.ON
	for hud in _huds:
		hud.set_hint("jump", hint)
		hud.set_toggle("jump", state)
		hud.set_progress("jump", t)
		hud.set_warning("jump", "Super Jump: risk of dizziness!" if active else "")
		hud.set_note("jump", "crouch and jump for super jump" if active else "")


## Zeigt Hand, Aktionsname der Taste und das aktive Controller-Profil (OpenXR) im Blickfeld.
## Damit sieht man, ob die Brille das Focus-3-Profil nutzt (dann kommen A/B/X/Y als
## ax_button/by_button) oder auf ein einfaches Profil zurückfällt (nur select/menu).
func _show_button_info(button_name: String, hand_index: int) -> void:
	if not SitusSettings.get_show_button_names():
		return
	var ctrl := get_node_or_null("LeftHand" if hand_index == 0 else "RightHand") as XRController3D
	var profile := "?"
	if ctrl != null:
		var tracker := XRServer.get_tracker(ctrl.tracker) as XRPositionalTracker
		if tracker != null and tracker.profile != "":
			profile = tracker.profile.get_file()   # z. B. vive_focus3_controller
	_show_hint("%s: %s\nProfile: %s" % ["left" if hand_index == 0 else "right", button_name, profile])


## Kurzer Hinweistext im Blickfeld (zeigt den Namen der gedrückten Taste), um die
## Sprungtaste in den Project Settings (Situs Core → Jump → Button) einzustellen.
func _show_hint(text: String) -> void:
	if _hint == null:
		_hint = Label3D.new()
		_hint.font_size = 28
		_hint.pixel_size = 0.0008
		_hint.no_depth_test = true
		_hint.render_priority = 10
		_hint.modulate = Color(1.0, 0.8, 0.2)
		_hint.outline_modulate = Color(0, 0, 0)
		_hint.position = Vector3(0.0, -0.14, -0.6)
		$XRCamera3D.add_child(_hint)
	_hint.text = text
	_hint.visible = true
	_hint_time = 2.0


## Startet den Boost-Sprung. Ignoriert, wenn abgeschaltet oder der Spieler noch fliegt.
func start_boost() -> void:
	if _boost.start():
		_jump_cool = jump_cooldown


## Höhe des echten Bodens (ohne Sprung). Der Körper des Avatars bleibt hier, auch wenn
## der Kopf beim Sprung oben ist (Kollisionsschutz für die anderen im Raum).
func get_floor_y() -> float:
	return global_position.y - _boost.offset


## Hebt den XR-Ursprung an und lässt ihn wieder herabgleiten.
func _update_boost(delta: float) -> void:
	global_position.y += _boost.step(delta)


## Merkt sich den linken Thumbstick (Bewegung).
func _on_left_stick(_action: String, value: Vector2) -> void:
	_stick_l = value


## Merkt sich den rechten Thumbstick (Drehung).
func _on_right_stick(_action: String, value: Vector2) -> void:
	_stick_r = value


## Pro Frame: Boost-Sprung, Long-Press, Bildrate im HUD, Sprung-Erkennung und Controller-Blitz.
func _process(delta: float) -> void:
	_update_boost(delta)
	_update_jump_hold(delta)
	_update_server_hold(delta)
	_update_passthrough(delta)
	_update_fps(delta)
	if _hint != null and _hint.visible:
		_hint_time -= delta
		if _hint_time <= 0.0:
			_hint.visible = false
	_update_hand_visuals(delta)


## Ein Controller gilt nur als aktiv, wenn er Tracking-Daten liefert und nicht auf dem
## Ursprung liegt (ausgeschaltete Controller melden sonst die Raummitte).
func _hand_tracked(ctrl: XRController3D) -> bool:
	return ctrl != null and ctrl.get_is_active() and ctrl.get_has_tracking_data() \
			and ctrl.position.length() > 0.02


## Kontrolle: Beim Drücken einer Controller-Taste blitzt der Controller-Quader kurz weiß auf.
func _flash_hand(_button_name: String, hand_index: int) -> void:
	_flash_t[hand_index] = 0.15


## Zeigt die eigenen Controller nur, wenn sie aktiv sind, in der eigenen Spielerfarbe
## (weiß beim Tastendruck).
func _update_hand_visuals(delta: float) -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.albedo_color = Color.WHITE
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var color := Color.WHITE
	if GameState.my_id != 0 and GameState.player_colors.has(GameState.my_id):
		color = GameState.player_colors[GameState.my_id]
	if _hand_mat == null or color != _hand_color:
		_hand_color = color
		_hand_mat = StandardMaterial3D.new()
		_hand_mat.albedo_color = color
		_hand_mat.roughness = 0.5
		_flash_on = [true, true]  # Material neu setzen (siehe unten)
		for hud in _huds:
			hud.set_color(color)   # Farbfläche COLOR im HUD
	for i in 2:
		var ctrl := get_node_or_null("LeftHand" if i == 0 else "RightHand") as XRController3D
		if ctrl == null:
			continue
		ctrl.visible = _hand_tracked(ctrl)
		_flash_t[i] = maxf(0.0, _flash_t[i] - delta)
		var flashing: bool = _flash_t[i] > 0.0
		if flashing != _flash_on[i]:
			_flash_on[i] = flashing
			var mesh := ctrl.get_node_or_null("ControllerMesh") as MeshInstance3D
			if mesh != null:
				mesh.set_surface_override_material(0, _flash_mat if flashing else _hand_mat)


## Bewegung und Senden der eigenen Pose an den Server (mit SEND_RATE).
func _physics_process(delta: float) -> void:
	_send_timer += delta
	if _send_timer >= SEND_RATE:
		_send_timer = 0.0
		_broadcast_position()
	_do_locomotion(delta)
	_detect_jump(delta)


## Hocke, dann Hochspringen erkennen (Kopfhöhe im Tracking-Raum, nur Auswertung der Höhe).
## Spätere Ansätze für den Fall, dass das nicht zuverlässig auslöst: docs/JUMP_FALLBACKS.md
func _detect_jump(delta: float) -> void:
	if delta <= 0.0 or not SitusSettings.get_jump_enabled() or not _jump_unlocked or _pt_on:
		return
	var cam := $XRCamera3D as XRCamera3D
	# Während des Flugs hebt sich der Ursprung mit: nur die Kopfhöhe relativ zum Ursprung zählt.
	var h: float = cam.position.y
	_jump_vy = lerpf(_jump_vy, (h - _jump_prev_h) / delta, 0.5)
	_jump_prev_h = h
	_jump_cool = maxf(0.0, _jump_cool - delta)
	if _jump_baseline < 0.0:
		if h > 0.8:
			_jump_baseline = h
		return
	if not _jump_crouched:
		if h < _jump_baseline - jump_crouch_drop:
			_jump_crouched = true
			_jump_crouch_t = 0.0
			_jump_crouch_min = h
		elif absf(_jump_vy) < 0.3:
			_jump_baseline = lerpf(_jump_baseline, h, 1.0 - exp(-delta / 3.0))
		return
	_jump_crouch_t += delta
	_jump_crouch_min = minf(_jump_crouch_min, h)
	if _jump_vy > jump_speed and h > _jump_crouch_min + 0.15 and _jump_cool <= 0.0:
		_jump_crouched = false
		start_boost()
	elif h > _jump_baseline - 0.15 or _jump_crouch_t > 2.5:
		_jump_crouched = false  # wieder aufgestanden oder zu lange unten


## Thumbstick-Bewegung und Drehung. Entfällt, wenn modul_sketch den Stick für die Strichstärke braucht.
func _do_locomotion(delta: float) -> void:
	# Mit dem Sketch-Modul gehört der Stick der Strichstärke. Fliegen und Drehen sind geparkt.
	if has_node("/root/SketchManager"):
		return
	# Im Multiplayer (mit Server verbunden): KEINE Thumbstick-Bewegung erlaubt!
	# Verhindert Virtual/Physical Offset in Co-located VR – Besucher bewegen sich rein physisch.
	# Nur im Offline- / Standalone-Modus für Einzelnutzer aktiv.
	if not SceneManager.standalone_mode or NetworkManager.client_connected_flag:
		return

	# Vor/Zurück: Controller mit größtem Y-Betrag gewinnt
	var fwd: float = _stick_l.y if abs(_stick_l.y) >= abs(_stick_r.y) else _stick_r.y
	# Rotation: Controller mit größtem X-Betrag gewinnt
	var turn: float = _stick_l.x if abs(_stick_l.x) >= abs(_stick_r.x) else _stick_r.x

	if abs(fwd) > 0.2:
		var cam := $XRCamera3D as XRCamera3D
		var forward := -cam.global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			forward = forward.normalized()
		global_position += forward * fwd * move_speed * delta
		_clamp_to_walk_area()

	if rotation_enabled and abs(turn) > 0.2:
		rotate_y(deg_to_rad(-turn * rotation_speed * delta))


## Hält den Spieler innerhalb der Spielfläche (Node XRWalkArea).
func _clamp_to_walk_area() -> void:
	var walk_area := get_tree().root.find_child("XRWalkArea", true, false) as MeshInstance3D
	if not walk_area or not walk_area.mesh is PlaneMesh:
		return
	var plane := walk_area.mesh as PlaneMesh
	var half_x := plane.size.x * 0.5 * walk_area.scale.x
	var half_z := plane.size.y * 0.5 * walk_area.scale.z
	var center := walk_area.global_position
	global_position.x = clamp(global_position.x, center.x - half_x, center.x + half_x)
	global_position.z = clamp(global_position.z, center.z - half_z, center.z + half_z)


## Schickt Kopf- und Controller-Posen an den Server (Avatar der anderen).
func _broadcast_position() -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	var cam: XRCamera3D = $XRCamera3D
	if not is_instance_valid(cam):
		return
	var body_floor := Vector3(cam.global_position.x, get_floor_y(), cam.global_position.z)
	var hands := PackedVector3Array()
	var mask := 0
	for i in 2:
		var ctrl := get_node_or_null("LeftHand" if i == 0 else "RightHand") as XRController3D
		var tracked: bool = _hand_tracked(ctrl)
		if tracked:
			mask |= 1 << i
			hands.append(ctrl.global_position)
			hands.append(ctrl.global_rotation)
		else:
			hands.append(Vector3.ZERO)
			hands.append(Vector3.ZERO)
	NetworkManager.send_player_state(body_floor, cam.global_position, cam.global_rotation, hands, mask)


# ══════════════════════════════════════════════════════════════════
#  Passthrough: schwarzer Hintergrund wird durchsichtig (Grip lange halten)
# ══════════════════════════════════════════════════════════════════

## Grip gedrückt: die Haltezeit für das Umschalten beginnt.
func _on_passthrough_hold_start(button_name: String, hand_index: int) -> void:
	if button_name != "grip_click":
		return
	_pt_hand = hand_index
	_pt_time = 0.0
	_pt_done = false


## Zählt die Grip-Haltezeit hoch und schaltet bei Erreichen um. Solange Passthrough an ist,
## werden neu geladene Szenen (eigenes WorldEnvironment) alle halbe Sekunde nachgezogen.
func _update_passthrough(delta: float) -> void:
	if _pt_on:
		_pt_scan -= delta
		if _pt_scan <= 0.0:
			_pt_scan = 0.5
			_apply_passthrough_envs(true)
	if _pt_hand < 0 or _pt_done:
		return
	_pt_time += delta
	if _pt_time >= SitusSettings.get_jump_hold():
		_pt_done = true
		var ctrl := get_node_or_null("LeftHand" if _pt_hand == 0 else "RightHand") as XRController3D
		if ctrl != null:
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.7, 0.2, 0.0)
		_set_passthrough(not _pt_on)
	_update_passthrough_hud()


## Schaltet den Umgebungs-Blendmodus der Brille (Alpha, sonst Additiv) und den transparenten
## Hintergrund. Meldet im HUD, wenn die Brille es nicht anbietet.
func _set_passthrough(on: bool) -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr == null:
		_pt_msg = "no OpenXR"
		hud_log("passthrough: no OpenXR")
		return
	if on:
		var modes: Array = xr.get_supported_environment_blend_modes()
		var mode := -1
		if XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in modes:
			mode = XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
		elif XRInterface.XR_ENV_BLEND_MODE_ADDITIVE in modes:
			mode = XRInterface.XR_ENV_BLEND_MODE_ADDITIVE
		if mode < 0:
			_pt_msg = "not supported (modes %s)" % str(modes)
			print("[XRPlayer] Passthrough nicht unterstützt, Modi: ", modes)
			hud_log("passthrough not supported %s" % str(modes))
			return
		xr.environment_blend_mode = mode as XRInterface.EnvironmentBlendMode
		get_viewport().transparent_bg = true
		_pt_msg = "alpha" if mode == XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND else "additive"
	else:
		xr.environment_blend_mode = XRInterface.XR_ENV_BLEND_MODE_OPAQUE
		get_viewport().transparent_bg = false
		_pt_msg = ""
	_pt_on = on
	_pt_scan = 0.0
	_apply_passthrough_envs(on)
	_update_jump_hud()   # Super Jump ist bei Passthrough gesperrt
	hud_log("passthrough on (%s)" % _pt_msg if on else "passthrough off")
	print("[XRPlayer] Passthrough %s (%s)" % ["an" if on else "aus", _pt_msg])


## Setzt bei allen WorldEnvironment-Nodes den Hintergrund auf Clear Color (an) oder zurück (aus).
func _apply_passthrough_envs(on: bool) -> void:
	if on:
		RenderingServer.set_default_clear_color(Color(0, 0, 0, 0))
		for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = (node as WorldEnvironment).environment
			if env != null and not _pt_envs.has(env):
				_pt_envs[env] = env.background_mode
				env.background_mode = Environment.BG_CLEAR_COLOR
	else:
		RenderingServer.set_default_clear_color(Color(0.3, 0.3, 0.3))
		for env: Environment in _pt_envs:
			if is_instance_valid(env):
				env.background_mode = _pt_envs[env]
		_pt_envs.clear()


## Passthrough im HUD: Indikator, beim Halten der Haltebalken statt "hold [Grip]".
func _update_passthrough_hud() -> void:
	var t := -1.0
	if _pt_hand >= 0 and not _pt_done and _pt_time > 0.25:
		t = clampf(_pt_time / SitusSettings.get_jump_hold(), 0.0, 1.0)
	for hud in _huds:
		hud.set_toggle("passthrough", HandHud.Toggle.ON if _pt_on else HandHud.Toggle.OFF)
		hud.set_progress("passthrough", t)
