extends Node

## server_discovery.gd – Findet Situs-Server im lokalen Netz.
##
## Server:  hört auf DISCOVERY_PORT und antwortet auf jede Suchanfrage direkt an den
##          Absender mit Servername, ENet-Port und Projektname.
## Client:  schickt die Anfrage per UDP-Broadcast und sammelt die Antworten in `servers`
##          (IP → Info). Nur Server desselben Projekts werden aufgenommen. Die Suche kann
##          dauerhaft weiterlaufen (set_slow): Server, die länger nicht antworten, fallen aus
##          der Liste, neue kommen dazu. Grundlage der Serverauswahl in VR.
##
## Es genügt Broadcast hin und eine normale Antwort zurück. Android braucht dafür keinen
## Multicast-Lock. Am Server-PC muss eingehend UDP DISCOVERY_PORT erlaubt sein.

## Ein neuer Server hat geantwortet.
signal server_found(ip: String, info: Dictionary)
## Die Liste hat sich geändert (Server neu oder verschwunden).
signal servers_changed

const DISCOVERY_PORT: int = 7778
const QUERY := "SITUS?1"
const REPLY := "SITUS!1"
const QUERY_INTERVAL: float = 0.5
## Nach dem Verbinden läuft die Suche weiter, aber seltener.
const SLOW_INTERVAL: float = 2.0
## Ein Server, der so lange nicht geantwortet hat, verschwindet aus der Liste (Millisekunden).
const STALE_MS: int = 7000

## IP → {name, port, project, seen} (seen = Zeitpunkt der letzten Antwort, Millisekunden)
var servers: Dictionary = {}

## Name, den dieser Server in seiner Antwort nennt. Leer = Rechnername.
var own_name: String = ""

var _udp: PacketPeerUDP = null
var _responding: bool = false
var _searching: bool = false
var _timer: float = 0.0
var _interval: float = QUERY_INTERVAL
var _game_port: int = 7777


## Server: auf Suchanfragen antworten.
func start_responding(game_port: int) -> void:
	stop()
	_game_port = game_port
	_udp = PacketPeerUDP.new()
	var err := _udp.bind(DISCOVERY_PORT, "0.0.0.0")
	if err != OK:
		push_warning("[Discovery] Port %d nicht frei (Error %d), Server ist nicht auffindbar." % [DISCOVERY_PORT, err])
		_udp = null
		return
	_responding = true
	print("[Discovery] Antworte auf Suchanfragen, UDP %d" % DISCOVERY_PORT)


## Client: nach Servern suchen, bis stop() gerufen wird.
func start_searching() -> void:
	stop()
	servers.clear()
	_interval = QUERY_INTERVAL
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	var err := _udp.bind(0, "0.0.0.0")
	if err != OK:
		push_warning("[Discovery] UDP-Socket nicht möglich (Error %d)" % err)
		_udp = null
		return
	_searching = true
	_timer = 0.0


## Suche seltener wiederholen (nach der Wahl eines Servers), die Liste bleibt aktuell.
func set_slow(slow: bool) -> void:
	_interval = SLOW_INTERVAL if slow else QUERY_INTERVAL


func stop() -> void:
	_responding = false
	_searching = false
	if _udp != null:
		_udp.close()
		_udp = null


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if _udp == null:
		return
	if _searching:
		_timer -= delta
		if _timer <= 0.0:
			_timer = _interval
			_prune_stale()
			_send_query()
	while _udp != null and _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		if _responding and text == QUERY:
			_udp.set_dest_address(ip, port)
			_udp.put_packet((REPLY + JSON.stringify(_own_info())).to_utf8_buffer())
		elif _searching and text.begins_with(REPLY):
			_add_server(ip, text.substr(REPLY.length()))


func _own_info() -> Dictionary:
	var host := own_name.strip_edges()
	if host.is_empty():
		host = OS.get_environment("COMPUTERNAME")
	if host.is_empty():
		host = OS.get_environment("HOSTNAME")
	return {"name": host, "port": _game_port, "project": _project_name()}


func _project_name() -> String:
	return str(ProjectSettings.get_setting("application/config/name", ""))


func _add_server(ip: String, json: String) -> void:
	var info: Variant = JSON.parse_string(json)
	if not info is Dictionary or info.get("project", "") != _project_name():
		return
	var is_new := not servers.has(ip)
	var changed: bool = is_new or servers[ip].get("name", "") != info.get("name", "")
	info["seen"] = Time.get_ticks_msec()
	servers[ip] = info
	if is_new:
		print("[Discovery] Server gefunden: %s (%s)" % [ip, info.get("name", "?")])
		server_found.emit(ip, info)
	if changed:
		servers_changed.emit()


## Entfernt Server, die lange nicht geantwortet haben (nur während die Suche läuft).
func _prune_stale() -> void:
	var now := Time.get_ticks_msec()
	var removed := false
	for ip: String in servers.keys():
		if now - int(servers[ip].get("seen", now)) > STALE_MS:
			print("[Discovery] Server verschwunden: ", ip)
			servers.erase(ip)
			removed = true
	if removed:
		servers_changed.emit()


## Anfrage an alle: allgemeiner Broadcast und je lokaler Schnittstelle die Adresse x.y.z.255
## (Windows schickt 255.255.255.255 sonst nur über eine Netzwerkkarte).
func _send_query() -> void:
	var targets := {"255.255.255.255": true}
	for addr: String in IP.get_local_addresses():
		if "." in addr and not addr.begins_with("127.") and not addr.begins_with("169.254."):
			targets[addr.get_slice(".", 0) + "." + addr.get_slice(".", 1) + "." + addr.get_slice(".", 2) + ".255"] = true
	var packet := QUERY.to_utf8_buffer()
	for target: String in targets:
		if _udp.set_dest_address(target, DISCOVERY_PORT) == OK:
			_udp.put_packet(packet)
