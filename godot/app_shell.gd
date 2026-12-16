extends Node
## app_shell.gd – Autoload "AppShell": kleine Dinge rund um die App, ohne Situs Core zu aendern.
##
##   Version im Titel des Startbildschirms ("Spatial Insights 1.261216.1").
##   Version in VR einmal nach dem Start mittig einblenden (5 s, dann ausblenden).
##   Controller-HUD (Situs Core, hand_hud.gd) mit mitgelieferter Monospace-Schrift: Das HUD
##   rechnet mit einem festen Zeichenraster. Systemschriften wie "monospace" gibt es nicht auf
##   jedem Geraet; ohne sie faellt Godot auf eine Proportionalschrift zurueck, und das HUD wirkt
##   zerrissen.
##
## Die Versionsnummer steht nur in project.godot (application/config/version). Das Feld
## version/name im Export-Preset bleibt leer, dann nimmt der Android-Export dieselbe Nummer.

const MONO_FONT := preload("res://fonts/DejaVuSansMono.ttf")
const BANNER_SECONDS := 5.0
const BANNER_FADE := 1.0

var version: String = ""
var _banner_shown := false


func _enter_tree() -> void:
	# Schon hier verbinden (nicht erst in _ready), damit kein frueh hinzugefuegter Knoten fehlt.
	version = str(ProjectSettings.get_setting("application/config/version", ""))
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is Label and node.name == "Title" \
			and (node as Label).text == str(ProjectSettings.get_setting("application/config/name", "")):
		if not version.is_empty():
			(node as Label).text += "  " + version
	elif node is XRCamera3D and not _banner_shown and _xr_active():
		_banner_shown = true
		_show_banner.call_deferred(node)
	else:
		var script: Script = node.get_script()
		if script != null and script.resource_path.ends_with("hand_hud.gd") and node.get("font") == null:
			node.set("font", MONO_FONT)


func _xr_active() -> bool:
	var xr := XRServer.primary_interface
	return xr != null and xr.is_initialized()


## Version 1,5 m vor den Augen, folgt dem Kopf, liegt ueber allem, blendet nach 5 s aus.
func _show_banner(camera: XRCamera3D) -> void:
	if version.is_empty() or not is_instance_valid(camera):
		return
	var label := Label3D.new()
	label.text = "%s\n%s" % [ProjectSettings.get_setting("application/config/name", ""), version]
	label.font = MONO_FONT
	label.font_size = 64
	label.outline_size = 12
	label.pixel_size = 0.0012
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.position = Vector3(0.0, 0.0, -1.5)
	camera.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(BANNER_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, BANNER_FADE)
	tween.parallel().tween_property(label, "outline_modulate:a", 0.0, BANNER_FADE)
	tween.tween_callback(label.queue_free)
