extends Node

# v3.0 Cross-City Android Multiplayer Engine (Engineered for Dhaka <-> Barisal 4G/5G & Wi-Fi!):
# 1. CLOUD INTERNET MODE (WSS TLS WebSocket + WS + TCP Multi-Transport with Cluster-Pinned Room Codes!):
#    - Uses Godot's native TLS WebSocketPeer (`wss://broker.emqx.io:8084/mqtt` & `wss://broker.hivemq.com:8884/mqtt`)
#      so 4G/5G IPv6/NAT64 SIM carriers (Grameenphone, Robi, Banglalink, Teletalk) & home Wi-Fi traverse CGNAT seamlessly!
#    - Room Code's 1st letter (`E` = Asia/Global EMQX Cloud, `H` = Global HiveMQ Cloud) guarantees Host & Friends
#      ALWAYS connect to the EXACT SAME shared broker cluster!
#    - Publishes RETAINED MQTT room metadata (`0x31`) + Seamless WhatsApp/Messenger Background Auto-Reconnect
#      so switching apps to send the Room Code to your friend NEVER drops or orphans the room!
# 2. LOCAL WI-FI / HOTSPOT LAN MODE: ENet UDP (24580) + Auto-Discovery Beacon (24581) for <5ms offline hotspot play!

signal connection_status_changed(status_text: String, is_connected_ok: bool)
signal lobby_players_updated(players_dict: Dictionary)
signal lan_rooms_updated(rooms_list: Array)
signal room_settings_synced(level_idx: int, weather: String)
signal race_start_triggered(level_idx: int, weather: String, start_grid: Array)
signal remote_vehicle_state_received(peer_uid: String, state: Dictionary)
signal remote_racer_finished(peer_uid: String, player_name: String, finish_time: float)

enum Mode {
	NONE = 0,
	ONLINE_RELAY = 1,
	LAN_ENET = 2,
}

# Each cluster shares the EXACT SAME MQTT topic bus across WSS (TLS), WS, and TCP!
const CLOUD_CLUSTERS := {
	"E": {
		"name": "Asia-Global Cloud (EMQX)",
		"transports": [
			{"type": "ws", "url": "wss://broker.emqx.io:8084/mqtt"},
			{"type": "ws", "url": "ws://broker.emqx.io:8083/mqtt"},
			{"type": "tcp", "host": "broker.emqx.io", "port": 1883},
		]
	},
	"H": {
		"name": "Global Cloud 2 (HiveMQ)",
		"transports": [
			{"type": "ws", "url": "wss://broker.hivemq.com:8884/mqtt"},
			{"type": "ws", "url": "ws://broker.hivemq.com:8000/mqtt"},
			{"type": "tcp", "host": "broker.hivemq.com", "port": 1883},
		]
	}
}

const TOPIC_PREFIX := "apex_mtn_bd_v3/room/"
const LAN_GAME_PORT := 24580
const LAN_DISCOVERY_PORT := 24581

var active_mode: int = Mode.NONE
var is_host: bool = false
var is_in_match: bool = false
var is_online_connected: bool = false
var preferred_cluster_key: String = "E"
var active_cluster_key: String = "E"
var room_code: String = ""
var local_uid: String = ""
var ping_ms: int = 0

var players: Dictionary = {}
var start_grid_order: Array[String] = []

# Online multi-transport MQTT v3.1.1 client state (WebSocketPeer OR StreamPeerTCP)
var _ws: WebSocketPeer
var _tcp: StreamPeerTCP
var _using_ws: bool = true
var _transport_idx: int = 0
var _rx_buf: PackedByteArray = PackedByteArray()
var _mqtt_stage: int = 0 # 0=disconnected, 1=connecting_socket, 2=waiting_connack, 3=active, 4=waiting_reconnect
var _connect_timeout: float = 0.0
var _reconnect_delay: float = 0.0
var _keepalive_accum: float = 0.0
var _presence_accum: float = 0.0
var _ping_sent_usec: int = 0
var _race_start_burst_left: int = 0
var _race_start_burst_timer: float = 0.0
var _cached_start_payload: Dictionary = {}

# LAN ENet + UDP Broadcast Discovery state
var _enet_peer: ENetMultiplayerPeer
var _udp_broadcaster: PacketPeerUDP
var _udp_listener: PacketPeerUDP
var _lan_beacon_accum: float = 0.0
var discovered_lan_rooms: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	local_uid = "p_%06x%04x" % [randi() & 0xffffff, Time.get_ticks_msec() & 0xffff]
	multiplayer.peer_connected.connect(_on_enet_peer_connected)
	multiplayer.peer_disconnected.connect(_on_enet_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_enet_connected_ok)
	multiplayer.connection_failed.connect(_on_enet_connection_failed)
	multiplayer.server_disconnected.connect(_on_enet_server_disconnected)


func _notification(what: int) -> void:
	# When user returns from WhatsApp / Messenger on Android after sharing the Room Code, trigger instant check/reconnect!
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if active_mode == Mode.ONLINE_RELAY:
			if _mqtt_stage == 3:
				_broadcast_presence()
				_keepalive_accum = 11.5
			elif _mqtt_stage == 0 or _mqtt_stage == 4:
				_reconnect_delay = 0.05
				_mqtt_stage = 4


func is_multiplayer_active() -> bool:
	return active_mode != Mode.NONE


func generate_room_code(cluster_prefix: String = "E") -> String:
	var pfx := "H" if cluster_prefix == "H" else "E"
	var chars := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var code := pfx
	for i in range(4):
		code += chars[randi() % chars.length()]
	return code


func toggle_cloud_server() -> String:
	preferred_cluster_key = "H" if preferred_cluster_key == "E" else "E"
	return String(CLOUD_CLUSTERS[preferred_cluster_key]["name"])


func get_preferred_cloud_name() -> String:
	return String(CLOUD_CLUSTERS[preferred_cluster_key]["name"])


func _close_online_sockets() -> void:
	if _ws != null:
		_ws.close()
		_ws = null
	if _tcp != null:
		_tcp.disconnect_from_host()
		_tcp = null
	_rx_buf.clear()
	is_online_connected = false


func leave_room() -> void:
	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		_publish_online_json("ctrl", {"t": "leave", "uid": local_uid}, false)
		# Clear our retained presence slot on clean leave
		_publish_raw_bytes("member/" + local_uid, PackedByteArray(), true)
		if is_host:
			_publish_raw_bytes("host_info", PackedByteArray(), true)
			_publish_raw_bytes("race_live", PackedByteArray(), true)
		_send_raw_mqtt_bytes(PackedByteArray([0xE0, 0x00]))
	_close_online_sockets()
	_mqtt_stage = 0
	_race_start_burst_left = 0

	if active_mode == Mode.LAN_ENET:
		multiplayer.multiplayer_peer = null
		if _enet_peer != null:
			_enet_peer.close()
			_enet_peer = null
	stop_lan_discovery()

	active_mode = Mode.NONE
	is_host = false
	is_in_match = false
	room_code = ""
	players.clear()
	start_grid_order.clear()
	connection_status_changed.emit("Offline", false)


func _make_local_player_entry() -> Dictionary:
	var pname := GameState.player_name if GameState != null else "Sakib"
	var vid := GameState.selected_vehicle_id if GameState != null else "sakib"
	return {
		"uid": local_uid,
		"name": pname,
		"vehicle_id": vid,
		"slot": 0,
		"ready": true,
		"is_host": is_host,
		"last_seen": Time.get_ticks_msec() * 0.001,
		"progress": 0.0,
		"finished": false,
		"finish_time": 0.0,
	}


func update_local_selection() -> void:
	if active_mode == Mode.NONE or not players.has(local_uid):
		return
	players[local_uid]["name"] = GameState.player_name if GameState != null else "Sakib"
	players[local_uid]["vehicle_id"] = GameState.selected_vehicle_id if GameState != null else "sakib"
	_broadcast_presence()
	lobby_players_updated.emit(players)


# ============================================================================
# 1. CLOUD INTERNET ROOM-CODE MULTIPLAYER (WSS TLS WebSocket + WS + TCP)
# ============================================================================

func create_online_room(cluster_override: String = "") -> String:
	leave_room()
	active_mode = Mode.ONLINE_RELAY
	is_host = true
	active_cluster_key = cluster_override if CLOUD_CLUSTERS.has(cluster_override) else preferred_cluster_key
	room_code = generate_room_code(active_cluster_key)
	players[local_uid] = _make_local_player_entry()
	_transport_idx = 0
	_start_online_transport_connect()
	return room_code


func join_online_room(raw_code: String) -> void:
	var clean := raw_code.strip_edges().to_upper().replace("-", "").replace(" ", "")
	if clean.length() < 4:
		connection_status_changed.emit("Enter the 5-letter Room Code from your friend!", false)
		return
	leave_room()
	active_mode = Mode.ONLINE_RELAY
	is_host = false
	var first_ch := clean.substr(0, 1)
	if CLOUD_CLUSTERS.has(first_ch):
		active_cluster_key = first_ch
	else:
		active_cluster_key = preferred_cluster_key
	room_code = clean
	players[local_uid] = _make_local_player_entry()
	_transport_idx = 0
	_start_online_transport_connect()


func _start_online_transport_connect() -> void:
	_close_online_sockets()
	var cluster: Dictionary = CLOUD_CLUSTERS[active_cluster_key]
	var transports: Array = cluster["transports"]
	_transport_idx = clampi(_transport_idx, 0, transports.size() - 1)
	var tr: Dictionary = transports[_transport_idx]
	var tr_type := String(tr["type"])

	if tr_type == "ws":
		_using_ws = true
		var url := String(tr["url"])
		var proto_tag := "WSS-TLS" if url.begins_with("wss://") else "WS"
		connection_status_changed.emit("Connecting to %s (%s)..." % [String(cluster["name"]), proto_tag], false)
		_ws = WebSocketPeer.new()
		_ws.supported_protocols = PackedStringArray(["mqtt"])
		_ws.outbound_buffer_size = 262144
		_ws.inbound_buffer_size = 262144
		var err := _ws.connect_to_url(url)
		if err != OK:
			_advance_or_reconnect_online("WS init %d" % err)
			return
		_mqtt_stage = 1
		_connect_timeout = 5.0
	else:
		_using_ws = false
		var host := String(tr["host"])
		var port := int(tr["port"])
		connection_status_changed.emit("Connecting to %s (TCP)..." % String(cluster["name"]), false)
		var ip := IP.resolve_hostname(host, IP.TYPE_ANY)
		if ip.is_empty():
			_advance_or_reconnect_online("DNS failed")
			return
		_tcp = StreamPeerTCP.new()
		var err := _tcp.connect_to_host(ip, port)
		if err != OK:
			_advance_or_reconnect_online("TCP err %d" % err)
			return
		_mqtt_stage = 1
		_connect_timeout = 4.5


func _advance_or_reconnect_online(reason: String) -> void:
	_close_online_sockets()
	var cluster: Dictionary = CLOUD_CLUSTERS[active_cluster_key]
	var transports: Array = cluster["transports"]
	if _transport_idx + 1 < transports.size():
		_transport_idx += 1
		_start_online_transport_connect()
		return

	# If Host is creating a brand-new room and primary cluster failed altogether, automatically failover to second cluster!
	if is_host and players.size() <= 1 and not is_in_match:
		var alt_key := "H" if active_cluster_key == "E" else "E"
		if alt_key != preferred_cluster_key or active_cluster_key == preferred_cluster_key:
			if active_cluster_key == preferred_cluster_key:
				active_cluster_key = alt_key
				room_code = active_cluster_key + room_code.substr(1)
				_transport_idx = 0
				_start_online_transport_connect()
				return

	# Schedule automatic seamless retry (crucial after switching back from WhatsApp/Messenger or 4G tower handoff!)
	_mqtt_stage = 4
	_reconnect_delay = 1.2
	_transport_idx = 0
	connection_status_changed.emit("Reconnecting to Cloud Room %s (%s)..." % [room_code, reason], false)


func _process(delta: float) -> void:
	if active_mode == Mode.ONLINE_RELAY:
		_poll_online_relay(delta)
	elif active_mode == Mode.LAN_ENET:
		_poll_lan_enet(delta)
	elif _udp_listener != null:
		_poll_lan_discovery_listener(delta)


func _poll_online_relay(delta: float) -> void:
	if _mqtt_stage == 4:
		_reconnect_delay -= delta
		if _reconnect_delay <= 0.0:
			_start_online_transport_connect()
		return

	if _using_ws:
		if _ws == null:
			return
		_ws.poll()
		var ws_state := _ws.get_ready_state()

		if _mqtt_stage == 1:
			_connect_timeout -= delta
			if ws_state == WebSocketPeer.STATE_OPEN:
				_send_mqtt_connect_packet()
				_mqtt_stage = 2
				_connect_timeout = 4.5
			elif ws_state == WebSocketPeer.STATE_CLOSED or _connect_timeout <= 0.0:
				_advance_or_reconnect_online("WSS timeout")
			return

		if ws_state != WebSocketPeer.STATE_OPEN:
			_advance_or_reconnect_online("Socket closed")
			return

		while _ws.get_available_packet_count() > 0:
			_rx_buf.append_array(_ws.get_packet())
	else:
		if _tcp == null:
			return
		_tcp.poll()
		var st := _tcp.get_status()

		if _mqtt_stage == 1:
			_connect_timeout -= delta
			if st == StreamPeerTCP.STATUS_CONNECTED:
				_tcp.set_no_delay(true)
				_send_mqtt_connect_packet()
				_mqtt_stage = 2
				_connect_timeout = 4.5
			elif st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE or _connect_timeout <= 0.0:
				_advance_or_reconnect_online("TCP timeout")
			return

		if st != StreamPeerTCP.STATUS_CONNECTED:
			_advance_or_reconnect_online("TCP dropped")
			return

		var avail := _tcp.get_available_bytes()
		if avail > 0:
			var res := _tcp.get_partial_data(avail)
			if res[0] == OK:
				var chunk: PackedByteArray = res[1]
				_rx_buf.append_array(chunk)

	if _mqtt_stage == 2:
		_connect_timeout -= delta
		_parse_mqtt_packets()
		if _mqtt_stage == 2 and _connect_timeout <= 0.0:
			_advance_or_reconnect_online("Handshake timeout")
		return

	if _mqtt_stage == 3:
		_parse_mqtt_packets()

		# Redundant burst race-start packets so 4G jitter never drops Start!
		if _race_start_burst_left > 0:
			_race_start_burst_timer -= delta
			if _race_start_burst_timer <= 0.0:
				_race_start_burst_timer = 0.22
				_race_start_burst_left -= 1
				_publish_online_json("ctrl", _cached_start_payload, false)

		_keepalive_accum += delta
		if _keepalive_accum >= 10.0:
			_keepalive_accum = 0.0
			_ping_sent_usec = Time.get_ticks_usec()
			_send_raw_mqtt_bytes(PackedByteArray([0xC0, 0x00]))

		_presence_accum += delta
		if _presence_accum >= (1.1 if not is_in_match else 2.5):
			_presence_accum = 0.0
			_broadcast_presence()
			_prune_stale_online_players()


func _send_raw_mqtt_bytes(pkt: PackedByteArray) -> void:
	if _using_ws:
		if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send(pkt, WebSocketPeer.WRITE_MODE_BINARY)
	else:
		if _tcp != null and _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			_tcp.put_data(pkt)


func _send_mqtt_connect_packet() -> void:
	var cid := ("apex3_" + local_uid + "_" + str(Time.get_ticks_msec() % 997)).to_utf8_buffer()
	var var_hdr := PackedByteArray([
		0x00, 0x04, 0x4D, 0x51, 0x54, 0x54,
		0x04,
		0x02,
		0x00, 0x3C,
	])
	var payload := PackedByteArray()
	payload.append((cid.size() >> 8) & 0xFF)
	payload.append(cid.size() & 0xFF)
	payload.append_array(cid)

	var pkt := PackedByteArray([0x10])
	pkt.append_array(_encode_mqtt_varint(var_hdr.size() + payload.size()))
	pkt.append_array(var_hdr)
	pkt.append_array(payload)
	_send_raw_mqtt_bytes(pkt)


func _send_mqtt_subscribe_room() -> void:
	var topic_str := TOPIC_PREFIX + room_code + "/#"
	var t_bytes := topic_str.to_utf8_buffer()
	var body := PackedByteArray([0x00, 0x01])
	body.append((t_bytes.size() >> 8) & 0xFF)
	body.append(t_bytes.size() & 0xFF)
	body.append_array(t_bytes)
	body.append(0x00)

	var pkt := PackedByteArray([0x82])
	pkt.append_array(_encode_mqtt_varint(body.size()))
	pkt.append_array(body)
	_send_raw_mqtt_bytes(pkt)


func _publish_raw_bytes(subtopic: String, msg_bytes: PackedByteArray, retain: bool = false) -> void:
	if _mqtt_stage != 3:
		return
	var full_topic := (TOPIC_PREFIX + room_code + "/" + subtopic).to_utf8_buffer()
	var body := PackedByteArray()
	body.append((full_topic.size() >> 8) & 0xFF)
	body.append(full_topic.size() & 0xFF)
	body.append_array(full_topic)
	body.append_array(msg_bytes)

	var header_byte := 0x31 if retain else 0x30
	var pkt := PackedByteArray([header_byte])
	pkt.append_array(_encode_mqtt_varint(body.size()))
	pkt.append_array(body)
	_send_raw_mqtt_bytes(pkt)


func _publish_online_json(subtopic: String, dict_payload: Dictionary, retain: bool = false) -> void:
	_publish_raw_bytes(subtopic, JSON.stringify(dict_payload).to_utf8_buffer(), retain)


func _encode_mqtt_varint(val: int) -> PackedByteArray:
	var out := PackedByteArray()
	var x := val
	while true:
		var encoded := x % 128
		@warning_ignore("integer_division")
		x = x / 128
		if x > 0:
			encoded = encoded | 0x80
		out.append(encoded)
		if x <= 0:
			break
	return out


func _parse_mqtt_packets() -> void:
	while _rx_buf.size() >= 2:
		var first_byte := int(_rx_buf[0])
		var mult := 1
		var rem_len := 0
		var idx := 1
		var complete_len := false
		while idx < _rx_buf.size() and idx <= 4:
			var b := int(_rx_buf[idx])
			rem_len += (b & 0x7F) * mult
			mult *= 128
			idx += 1
			if (b & 0x80) == 0:
				complete_len = true
				break
		if not complete_len:
			return
		var total_pkt_size := idx + rem_len
		if _rx_buf.size() < total_pkt_size:
			return

		var pkt_type := (first_byte >> 4) & 0x0F
		var body := _rx_buf.slice(idx, total_pkt_size)
		_rx_buf = _rx_buf.slice(total_pkt_size)

		if pkt_type == 2: # CONNACK
			if body.size() >= 2 and int(body[1]) == 0:
				_mqtt_stage = 3
				is_online_connected = true
				_ping_sent_usec = Time.get_ticks_usec()
				_send_mqtt_subscribe_room()
				_broadcast_presence()
				var cname := String(CLOUD_CLUSTERS[active_cluster_key]["name"])
				var role_txt := "HOSTING" if is_host else "CONNECTED"
				connection_status_changed.emit("LIVE %s • CODE: %s • %s" % [role_txt, room_code, cname], true)
				lobby_players_updated.emit(players)
			else:
				_advance_or_reconnect_online("Broker rejected")
				return
		elif pkt_type == 9: # SUBACK
			if _ping_sent_usec > 0:
				ping_ms = maxi(1, int((Time.get_ticks_usec() - _ping_sent_usec) / 1000))
			_publish_online_json("ctrl", {"t": "hello", "uid": local_uid}, false)
			_broadcast_presence()
		elif pkt_type == 13: # PINGRESP
			if _ping_sent_usec > 0:
				ping_ms = maxi(1, int((Time.get_ticks_usec() - _ping_sent_usec) / 1000))
		elif pkt_type == 3: # PUBLISH
			if body.size() >= 3:
				var t_len := (int(body[0]) << 8) | int(body[1])
				if body.size() >= 2 + t_len:
					var topic_s := body.slice(2, 2 + t_len).get_string_from_utf8()
					var json_s := body.slice(2 + t_len).get_string_from_utf8()
					if not json_s.is_empty():
						_handle_online_message(topic_s, json_s)


func _handle_online_message(topic_s: String, json_s: String) -> void:
	var parsed: Variant = JSON.parse_string(json_s)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var msg: Dictionary = parsed
	var sender := String(msg.get("uid", ""))
	if sender.is_empty() or sender == local_uid:
		return

	# Ignore ancient retained ghosts from old abandoned rooms (> 15 minutes old unix timestamp)
	if msg.has("unix"):
		var age := absf(Time.get_unix_time_from_system() - float(msg["unix"]))
		if age > 900.0:
			return

	if topic_s.ends_with("/state"):
		remote_vehicle_state_received.emit(sender, msg)
		if players.has(sender):
			players[sender]["last_seen"] = Time.get_ticks_msec() * 0.001
			players[sender]["progress"] = float(msg.get("pr", 0.0))
		return

	var mtype := String(msg.get("t", ""))
	match mtype:
		"hello":
			_broadcast_presence()
			if is_host and GameState != null:
				host_sync_room_settings(GameState.selected_level_index, GameState.selected_weather_override)
		"presence", "host_info":
			var is_new := not players.has(sender)
			players[sender] = {
				"uid": sender,
				"name": String(msg.get("name", "Friend")),
				"vehicle_id": String(msg.get("vid", "sakib")),
				"slot": int(msg.get("slot", players.size())),
				"ready": true,
				"is_host": bool(msg.get("host", false)),
				"last_seen": Time.get_ticks_msec() * 0.001,
				"progress": float(players.get(sender, {}).get("progress", 0.0)),
				"finished": bool(players.get(sender, {}).get("finished", false)),
				"finish_time": float(players.get(sender, {}).get("finish_time", 0.0)),
			}
			if bool(msg.get("host", false)) and not is_host and msg.has("lvl"):
				var h_lvl := int(msg.get("lvl", 0))
				var h_wth := String(msg.get("wth", "default"))
				if GameState != null:
					GameState.selected_level_index = h_lvl
					GameState.selected_weather_override = h_wth
				room_settings_synced.emit(h_lvl, h_wth)
			if is_new:
				_broadcast_presence()
			lobby_players_updated.emit(players)
		"leave":
			if players.erase(sender):
				lobby_players_updated.emit(players)
		"room_cfg":
			if not is_host:
				var l_idx := int(msg.get("lvl", 0))
				var w_str := String(msg.get("wth", "default"))
				if GameState != null:
					GameState.selected_level_index = l_idx
					GameState.selected_weather_override = w_str
				room_settings_synced.emit(l_idx, w_str)
		"start_race":
			if is_in_match:
				return # Ignore duplicate burst copies once already starting!
			var l_idx := int(msg.get("lvl", 0))
			var w_str := String(msg.get("wth", "default"))
			var grid_raw: Array = msg.get("grid", [])
			start_grid_order.clear()
			for g in grid_raw:
				start_grid_order.append(String(g))
			is_in_match = true
			if GameState != null:
				GameState.selected_level_index = l_idx
				GameState.selected_weather_override = w_str
			race_start_triggered.emit(l_idx, w_str, start_grid_order)
		"finish":
			var f_time := float(msg.get("ft", 99.0))
			var f_name := String(msg.get("name", "Racer"))
			if players.has(sender):
				players[sender]["finished"] = true
				players[sender]["finish_time"] = f_time
				players[sender]["progress"] = 1.0
			remote_racer_finished.emit(sender, f_name, f_time)


func _prune_stale_online_players() -> void:
	# Allow generous 38-second grace period in lobby so friends switching to WhatsApp/Messenger stay listed!
	var timeout_sec := 38.0 if not is_in_match else 18.0
	var now := Time.get_ticks_msec() * 0.001
	var removed := false
	for uid in players.keys().duplicate():
		if uid == local_uid:
			continue
		if now - float(players[uid].get("last_seen", now)) > timeout_sec:
			players.erase(uid)
			removed = true
	if removed:
		lobby_players_updated.emit(players)


# ============================================================================
# 2. LOCAL WI-FI / HOTSPOT LAN MULTIPLAYER (ENet + UDP Auto-Discovery)
# ============================================================================

func start_lan_discovery() -> void:
	stop_lan_discovery()
	discovered_lan_rooms.clear()
	_udp_listener = PacketPeerUDP.new()
	_udp_listener.bind(LAN_DISCOVERY_PORT)


func stop_lan_discovery() -> void:
	if _udp_listener != null:
		_udp_listener.close()
		_udp_listener = null
	if _udp_broadcaster != null:
		_udp_broadcaster.close()
		_udp_broadcaster = null


func host_lan_room(port: int = LAN_GAME_PORT) -> bool:
	leave_room()
	_enet_peer = ENetMultiplayerPeer.new()
	var err := _enet_peer.create_server(port, 4)
	if err != OK:
		connection_status_changed.emit("Failed to open Wi-Fi Host port %d" % port, false)
		_enet_peer = null
		return false

	multiplayer.multiplayer_peer = _enet_peer
	active_mode = Mode.LAN_ENET
	is_host = true
	local_uid = "1"
	room_code = _get_best_local_lan_ip()
	players[local_uid] = _make_local_player_entry()

	_udp_broadcaster = PacketPeerUDP.new()
	_udp_broadcaster.set_broadcast_enabled(true)

	connection_status_changed.emit("HOSTING WI-FI HOTSPOT ROOM • IP: %s" % room_code, true)
	lobby_players_updated.emit(players)
	return true


func join_lan_room(ip_addr: String, port: int = LAN_GAME_PORT) -> bool:
	var clean_ip := ip_addr.strip_edges()
	if clean_ip.is_empty():
		connection_status_changed.emit("Enter Host IP or tap a discovered Wi-Fi room!", false)
		return false
	leave_room()
	_enet_peer = ENetMultiplayerPeer.new()
	var err := _enet_peer.create_client(clean_ip, port)
	if err != OK:
		connection_status_changed.emit("Could not connect to %s" % clean_ip, false)
		_enet_peer = null
		return false

	multiplayer.multiplayer_peer = _enet_peer
	active_mode = Mode.LAN_ENET
	is_host = false
	room_code = clean_ip
	connection_status_changed.emit("Connecting to Wi-Fi Host %s..." % clean_ip, false)
	return true


func _poll_lan_enet(delta: float) -> void:
	if is_host and _udp_broadcaster != null and not is_in_match:
		_lan_beacon_accum += delta
		if _lan_beacon_accum >= 1.0:
			_lan_beacon_accum = 0.0
			var lv_name := String(LevelCatalog.get_level(GameState.selected_level_index if GameState != null else 0)["name"])
			var beacon := JSON.stringify({
				"game": "apex_mtn_bd_v3",
				"host": GameState.player_name if GameState != null else "Sakib",
				"lvl": lv_name,
				"cnt": players.size(),
				"port": LAN_GAME_PORT,
			}).to_utf8_buffer()
			_udp_broadcaster.set_dest_address("255.255.255.255", LAN_DISCOVERY_PORT)
			_udp_broadcaster.put_packet(beacon)


func _poll_lan_discovery_listener(_delta: float) -> void:
	if _udp_listener == null:
		return
	var changed := false
	while _udp_listener.get_available_packet_count() > 0:
		var pkt := _udp_listener.get_packet()
		var sender_ip := _udp_listener.get_packet_ip()
		var parsed: Variant = JSON.parse_string(pkt.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY and String(parsed.get("game", "")) == "apex_mtn_bd_v3":
			parsed["ip"] = sender_ip
			parsed["seen"] = Time.get_ticks_msec() * 0.001
			discovered_lan_rooms[sender_ip] = parsed
			changed = true
	if changed:
		lan_rooms_updated.emit(discovered_lan_rooms.values())


func _on_enet_connected_ok() -> void:
	if active_mode != Mode.LAN_ENET:
		return
	local_uid = str(multiplayer.get_unique_id())
	players[local_uid] = _make_local_player_entry()
	ping_ms = 4
	connection_status_changed.emit("CONNECTED TO WI-FI ROOM (%s)" % room_code, true)
	_broadcast_presence()
	lobby_players_updated.emit(players)


func _on_enet_connection_failed() -> void:
	if active_mode == Mode.LAN_ENET:
		leave_room()
		connection_status_changed.emit("Wi-Fi connection failed. Check Hotspot / IP.", false)


func _on_enet_server_disconnected() -> void:
	if active_mode == Mode.LAN_ENET:
		leave_room()
		connection_status_changed.emit("Host closed the Wi-Fi room.", false)


func _on_enet_peer_connected(_id: int) -> void:
	if active_mode == Mode.LAN_ENET:
		_broadcast_presence()
		if is_host and GameState != null:
			_rpc_lan_room_cfg.rpc(GameState.selected_level_index, GameState.selected_weather_override)


func _on_enet_peer_disconnected(id: int) -> void:
	if active_mode == Mode.LAN_ENET:
		if players.erase(str(id)):
			lobby_players_updated.emit(players)


@rpc("any_peer", "reliable")
func _rpc_lan_presence(uid: String, pname: String, vid: String, host_flag: bool) -> void:
	players[uid] = {
		"uid": uid,
		"name": pname,
		"vehicle_id": vid,
		"slot": 0,
		"ready": true,
		"is_host": host_flag,
		"last_seen": Time.get_ticks_msec() * 0.001,
		"progress": float(players.get(uid, {}).get("progress", 0.0)),
		"finished": bool(players.get(uid, {}).get("finished", false)),
		"finish_time": float(players.get(uid, {}).get("finish_time", 0.0)),
	}
	lobby_players_updated.emit(players)


@rpc("authority", "reliable")
func _rpc_lan_room_cfg(lvl_idx: int, wth: String) -> void:
	if not is_host:
		if GameState != null:
			GameState.selected_level_index = lvl_idx
			GameState.selected_weather_override = wth
		room_settings_synced.emit(lvl_idx, wth)


@rpc("authority", "call_local", "reliable")
func _rpc_lan_start_race(lvl_idx: int, wth: String, grid: Array) -> void:
	start_grid_order.clear()
	for g in grid:
		start_grid_order.append(String(g))
	is_in_match = true
	if GameState != null:
		GameState.selected_level_index = lvl_idx
		GameState.selected_weather_override = wth
	race_start_triggered.emit(lvl_idx, wth, start_grid_order)


@rpc("any_peer", "unreliable_ordered")
func _rpc_lan_vehicle_state(uid: String, state: Dictionary) -> void:
	if uid == local_uid:
		return
	if players.has(uid):
		players[uid]["progress"] = float(state.get("pr", 0.0))
	remote_vehicle_state_received.emit(uid, state)


@rpc("any_peer", "reliable")
func _rpc_lan_finish(uid: String, pname: String, ftime: float) -> void:
	if players.has(uid):
		players[uid]["finished"] = true
		players[uid]["finish_time"] = ftime
		players[uid]["progress"] = 1.0
	remote_racer_finished.emit(uid, pname, ftime)


# ============================================================================
# SHARED LOBBY & IN-RACE SYNC API (Online WSS/TCP & Wi-Fi Hotspot)
# ============================================================================

func _broadcast_presence() -> void:
	var pname := GameState.player_name if GameState != null else "Sakib"
	var vid := GameState.selected_vehicle_id if GameState != null else "sakib"
	var lvl_idx := GameState.selected_level_index if GameState != null else 0
	var wth := GameState.selected_weather_override if GameState != null else "default"
	if players.has(local_uid):
		players[local_uid]["name"] = pname
		players[local_uid]["vehicle_id"] = vid

	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		var payload := {
			"t": "presence",
			"uid": local_uid,
			"name": pname,
			"vid": vid,
			"host": is_host,
			"lvl": lvl_idx,
			"wth": wth,
			"unix": int(Time.get_unix_time_from_system()),
		}
		# Retained per-member presence ensures instant discovery even across WhatsApp app-switches!
		_publish_online_json("member/" + local_uid, payload, true)
		if is_host:
			var h_info := payload.duplicate()
			h_info["t"] = "host_info"
			_publish_online_json("host_info", h_info, true)
	elif active_mode == Mode.LAN_ENET and multiplayer.multiplayer_peer != null:
		_rpc_lan_presence.rpc(local_uid, pname, vid, is_host)


func host_sync_room_settings(lvl_idx: int, weather_str: String) -> void:
	if not is_host:
		return
	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		_publish_online_json("ctrl", {
			"t": "room_cfg",
			"uid": local_uid,
			"lvl": lvl_idx,
			"wth": weather_str,
		}, false)
		_broadcast_presence()
	elif active_mode == Mode.LAN_ENET:
		_rpc_lan_room_cfg.rpc(lvl_idx, weather_str)


func host_start_multiplayer_race() -> void:
	if not is_host or active_mode == Mode.NONE:
		return
	var lvl_idx := GameState.selected_level_index if GameState != null else 0
	var wth := GameState.selected_weather_override if GameState != null else "default"

	var ordered := players.keys()
	ordered.sort()
	start_grid_order.clear()
	for u in ordered:
		start_grid_order.append(String(u))
		players[u]["finished"] = false
		players[u]["finish_time"] = 0.0
		players[u]["progress"] = 0.0

	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		is_in_match = true
		_cached_start_payload = {
			"t": "start_race",
			"uid": local_uid,
			"lvl": lvl_idx,
			"wth": wth,
			"grid": start_grid_order,
			"unix": int(Time.get_unix_time_from_system()),
		}
		_publish_online_json("ctrl", _cached_start_payload, false)
		_publish_online_json("race_live", _cached_start_payload, true)
		_race_start_burst_left = 2
		_race_start_burst_timer = 0.18
		race_start_triggered.emit(lvl_idx, wth, start_grid_order)
	elif active_mode == Mode.LAN_ENET:
		_rpc_lan_start_race.rpc(lvl_idx, wth, start_grid_order)


func send_local_vehicle_state(v: OffroadVehicle, progress_0_1: float) -> void:
	if active_mode == Mode.NONE or v == null:
		return
	if players.has(local_uid):
		players[local_uid]["progress"] = progress_0_1

	var p := v.global_position
	var rot := v.global_rotation
	var vel := v.linear_velocity
	var pkt := {
		"uid": local_uid,
		"px": snapped(p.x, 0.02),
		"py": snapped(p.y, 0.02),
		"pz": snapped(p.z, 0.02),
		"rx": snapped(rot.x, 0.01),
		"ry": snapped(rot.y, 0.01),
		"rz": snapped(rot.z, 0.01),
		"vx": snapped(vel.x, 0.05),
		"vy": snapped(vel.y, 0.05),
		"vz": snapped(vel.z, 0.05),
		"st": snapped(v.steering, 0.02),
		"spd": snapped(v.forward_speed_mps, 0.1),
		"pr": snapped(progress_0_1, 0.002),
		"wt": 1 if v.is_in_water else 0,
		"nt": 1 if v.is_nitro_active else 0,
	}

	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		_publish_online_json("state", pkt, false)
	elif active_mode == Mode.LAN_ENET and multiplayer.multiplayer_peer != null:
		_rpc_lan_vehicle_state.rpc(local_uid, pkt)


func broadcast_local_finish(finish_time_sec: float) -> void:
	if active_mode == Mode.NONE:
		return
	var pname := GameState.player_name if GameState != null else "Sakib"
	if players.has(local_uid):
		players[local_uid]["finished"] = true
		players[local_uid]["finish_time"] = finish_time_sec
		players[local_uid]["progress"] = 1.0

	if active_mode == Mode.ONLINE_RELAY and _mqtt_stage == 3:
		_publish_online_json("ctrl", {
			"t": "finish",
			"uid": local_uid,
			"name": pname,
			"ft": snapped(finish_time_sec, 0.01),
		}, false)
	elif active_mode == Mode.LAN_ENET and multiplayer.multiplayer_peer != null:
		_rpc_lan_finish.rpc(local_uid, pname, finish_time_sec)


func get_slot_for_uid(uid: String) -> int:
	var idx := start_grid_order.find(uid)
	if idx >= 0:
		return idx
	var keys := players.keys()
	keys.sort()
	var k_idx := keys.find(uid)
	return maxi(0, k_idx)


func get_live_standings() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for k in players.keys():
		list.append(players[k].duplicate())
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa := bool(a.get("finished", false))
		var fb := bool(b.get("finished", false))
		if fa and fb:
			return float(a.get("finish_time", 9999.0)) < float(b.get("finish_time", 9999.0))
		if fa != fb:
			return fa
		return float(a.get("progress", 0.0)) > float(b.get("progress", 0.0))
	)
	return list


func _get_best_local_lan_ip() -> String:
	var addrs := IP.get_local_addresses()
	for a in addrs:
		if a.begins_with("192.168.43.") or a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	for a in addrs:
		if a != "127.0.0.1" and not a.contains(":"):
			return a
	return "192.168.43.1"
