class_name MultiplayerPanel
extends PanelContainer

signal vehicle_preview_changed(vehicle_id: String)
signal back_requested()

var _name_input: LineEdit
var _online_box: VBoxContainer
var _lan_box: VBoxContainer
var _lobby_box: VBoxContainer

var _tab_online_btn: Button
var _tab_lan_btn: Button
var _server_region_btn: Button
var _code_input: LineEdit
var _lan_ip_input: LineEdit
var _lan_rooms_list: VBoxContainer

var _status_lbl: Label
var _room_banner_lbl: Label
var _players_list_box: VBoxContainer
var _level_btn: Button
var _car_btn: Button
var _start_race_btn: Button

var _vehicles: Array[Dictionary] = []


func _ready() -> void:
	_vehicles = VehicleCatalog.get_all_vehicles()
	add_theme_stylebox_override("panel", UIThemeHelper.make_panel_style(UIThemeHelper.COL_BG_CARD, UIThemeHelper.COL_MULTIPLAYER, 16, 2))
	_build_ui()

	if MultiplayerManager != null:
		MultiplayerManager.connection_status_changed.connect(_on_status_changed)
		MultiplayerManager.lobby_players_updated.connect(_on_lobby_updated)
		MultiplayerManager.lan_rooms_updated.connect(_on_lan_rooms_updated)
		MultiplayerManager.room_settings_synced.connect(func(_l: int, _w: String) -> void: _refresh_lobby_controls())
		MultiplayerManager.race_start_triggered.connect(_on_race_starting)

	_switch_transport_tab(true)


func on_opened() -> void:
	if GameState != null and _name_input != null:
		_name_input.text = GameState.player_name
	_refresh_lobby_controls()


func _build_ui() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	add_child(root_v)

	# Header Row
	var hdr := HBoxContainer.new()
	var title := UIThemeHelper.make_label("ONLINE & HOTSPOT MULTIPLAYER", 22, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)

	var back_btn := Button.new()
	back_btn.text = "BACK"
	UIThemeHelper.style_button(back_btn, Color(0.24, 0.29, 0.38), Vector2(98, 44), 18)
	back_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null and not MultiplayerManager.is_multiplayer_active():
			MultiplayerManager.stop_lan_discovery()
		back_requested.emit()
	)
	hdr.add_child(back_btn)
	root_v.add_child(hdr)

	# 1-Tap Racer Name + Signature Presets (Nasrullah, Mahir, Sakib)
	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 6)
	id_row.add_child(UIThemeHelper.make_label("NAME:", 17))
	_name_input = LineEdit.new()
	_name_input.text = GameState.player_name if GameState != null else "Sakib"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_line_edit(_name_input, "Your Name", 19, Vector2(125, 44))
	_name_input.text_changed.connect(func(new_txt: String) -> void:
		if GameState != null:
			GameState.set_player_name(new_txt)
		if MultiplayerManager != null:
			MultiplayerManager.update_local_selection()
	)
	id_row.add_child(_name_input)

	for preset in [["Nasrullah", "nasrullah", Color(0.08, 0.40, 0.90)], ["Mahir", "mahir", Color(0.10, 0.68, 0.34)], ["Sakib", "sakib", Color(0.84, 0.14, 0.18)]]:
		var p_name: String = String(preset[0])
		var p_vid: String = String(preset[1])
		var p_col: Color = preset[2]
		var pb := Button.new()
		pb.text = p_name.to_upper()
		UIThemeHelper.style_button(pb, p_col, Vector2(104, 44), 14)
		pb.pressed.connect(func() -> void:
			_click()
			_name_input.text = p_name
			if GameState != null:
				GameState.set_player_name(p_name)
				GameState.selected_vehicle_id = p_vid
				GameState.save_game()
			if MultiplayerManager != null:
				MultiplayerManager.update_local_selection()
			vehicle_preview_changed.emit(p_vid)
			_refresh_lobby_controls()
		)
		id_row.add_child(pb)
	root_v.add_child(id_row)

	# Transport Mode Tabs: CLOUD INTERNET (Dhaka <-> Barisal 4G/Wi-Fi) vs LOCAL HOTSPOT
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	_tab_online_btn = Button.new()
	_tab_online_btn.text = "CLOUD ONLINE (ANY CITY / 4G)"
	_tab_online_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_tab_online_btn, UIThemeHelper.COL_MULTIPLAYER, Vector2(180, 46), 16)
	_tab_online_btn.pressed.connect(func() -> void:
		_click()
		_switch_transport_tab(true)
	)
	_tab_lan_btn = Button.new()
	_tab_lan_btn.text = "LOCAL WI-FI HOTSPOT"
	_tab_lan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_tab_lan_btn, Color(0.20, 0.25, 0.34), Vector2(180, 46), 16)
	_tab_lan_btn.pressed.connect(func() -> void:
		_click()
		_switch_transport_tab(false)
	)
	tab_row.add_child(_tab_online_btn)
	tab_row.add_child(_tab_lan_btn)
	root_v.add_child(tab_row)

	_status_lbl = UIThemeHelper.make_label("Play across Dhaka, Barisal, or anywhere via WSS Cloud Room Code!", 15, UIThemeHelper.COL_MUTED)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_v.add_child(_status_lbl)

	# --- A. CLOUD ONLINE INTERNET SETUP BOX ---
	_online_box = VBoxContainer.new()
	_online_box.add_theme_constant_override("separation", 8)
	root_v.add_child(_online_box)

	_server_region_btn = Button.new()
	var srv_name := MultiplayerManager.get_preferred_cloud_name() if MultiplayerManager != null else "Asia-Global Cloud (EMQX)"
	_server_region_btn.text = "CLOUD SERVER: %s  (TAP TO SWITCH)" % srv_name.to_upper()
	UIThemeHelper.style_button(_server_region_btn, Color(0.16, 0.34, 0.56), Vector2(300, 42), 14)
	_server_region_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			var next_srv := MultiplayerManager.toggle_cloud_server()
			_server_region_btn.text = "CLOUD SERVER: %s  (TAP TO SWITCH)" % next_srv.to_upper()
	)
	_online_box.add_child(_server_region_btn)

	var create_online_btn := Button.new()
	create_online_btn.text = "CREATE CLOUD ROOM (GET 5-LETTER CODE)"
	UIThemeHelper.style_button(create_online_btn, UIThemeHelper.COL_SUCCESS, Vector2(300, 56), 20, true)
	create_online_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.create_online_room()
			_refresh_lobby_controls()
	)
	_online_box.add_child(create_online_btn)

	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_code_input = LineEdit.new()
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_line_edit(_code_input, "ENTER FRIEND CODE (e.g. E7K9M)", 20, Vector2(210, 54))
	join_row.add_child(_code_input)

	var paste_btn := Button.new()
	paste_btn.text = "PASTE"
	UIThemeHelper.style_button(paste_btn, Color(0.22, 0.28, 0.38), Vector2(88, 54), 16)
	paste_btn.pressed.connect(func() -> void:
		_click()
		_code_input.text = DisplayServer.clipboard_get().strip_edges().to_upper().substr(0, 8)
	)
	join_row.add_child(paste_btn)

	var join_online_btn := Button.new()
	join_online_btn.text = "JOIN ▶"
	UIThemeHelper.style_button(join_online_btn, UIThemeHelper.COL_ACCENT, Vector2(126, 54), 21, true)
	join_online_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.join_online_room(_code_input.text)
			_refresh_lobby_controls()
	)
	join_row.add_child(join_online_btn)
	_online_box.add_child(join_row)

	# --- B. WI-FI / HOTSPOT LAN SETUP BOX ---
	_lan_box = VBoxContainer.new()
	_lan_box.visible = false
	_lan_box.add_theme_constant_override("separation", 8)
	root_v.add_child(_lan_box)

	var host_lan_btn := Button.new()
	host_lan_btn.text = "HOST WI-FI HOTSPOT ROOM"
	UIThemeHelper.style_button(host_lan_btn, UIThemeHelper.COL_SUCCESS, Vector2(300, 54), 20, true)
	host_lan_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null and MultiplayerManager.host_lan_room():
			_refresh_lobby_controls()
	)
	_lan_box.add_child(host_lan_btn)

	_lan_rooms_list = VBoxContainer.new()
	_lan_rooms_list.add_theme_constant_override("separation", 6)
	_lan_box.add_child(_lan_rooms_list)

	var lan_ip_row := HBoxContainer.new()
	lan_ip_row.add_theme_constant_override("separation", 8)
	_lan_ip_input = LineEdit.new()
	_lan_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_line_edit(_lan_ip_input, "Or Enter Host IP (e.g. 192.168.43.1)", 18, Vector2(220, 50))
	lan_ip_row.add_child(_lan_ip_input)
	var join_ip_btn := Button.new()
	join_ip_btn.text = "JOIN IP ▶"
	UIThemeHelper.style_button(join_ip_btn, UIThemeHelper.COL_ACCENT, Vector2(130, 50), 19)
	join_ip_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.join_lan_room(_lan_ip_input.text)
			_refresh_lobby_controls()
	)
	lan_ip_row.add_child(join_ip_btn)
	_lan_box.add_child(lan_ip_row)

	# --- C. ACTIVE MULTIPLAYER ROOM LOBBY ---
	_lobby_box = VBoxContainer.new()
	_lobby_box.visible = false
	_lobby_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_box.add_theme_constant_override("separation", 7)
	root_v.add_child(_lobby_box)

	var code_bar := HBoxContainer.new()
	code_bar.add_theme_constant_override("separation", 8)
	_room_banner_lbl = UIThemeHelper.make_label("CONNECTING...", 22, UIThemeHelper.COL_ACCENT_GOLD, HORIZONTAL_ALIGNMENT_LEFT, true)
	_room_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_bar.add_child(_room_banner_lbl)

	var copy_btn := Button.new()
	copy_btn.text = "COPY CODE"
	UIThemeHelper.style_button(copy_btn, UIThemeHelper.COL_INFO, Vector2(126, 44), 16)
	copy_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			DisplayServer.clipboard_set(MultiplayerManager.room_code)
			_status_lbl.text = "Copied '%s' — send on WhatsApp/Messenger! Room stays alive while you switch apps." % MultiplayerManager.room_code
	)
	code_bar.add_child(copy_btn)

	var leave_btn := Button.new()
	leave_btn.text = "LEAVE"
	UIThemeHelper.style_button(leave_btn, UIThemeHelper.COL_DANGER, Vector2(92, 44), 16)
	leave_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.leave_room()
		_refresh_lobby_controls()
	)
	code_bar.add_child(leave_btn)
	_lobby_box.add_child(code_bar)

	var cfg_row := HBoxContainer.new()
	cfg_row.add_theme_constant_override("separation", 8)
	_car_btn = Button.new()
	_car_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_car_btn, Color(0.16, 0.42, 0.70), Vector2(190, 46), 16)
	_car_btn.pressed.connect(_cycle_my_car)
	cfg_row.add_child(_car_btn)

	_level_btn = Button.new()
	_level_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIThemeHelper.style_button(_level_btn, Color(0.18, 0.50, 0.36), Vector2(210, 46), 16)
	_level_btn.pressed.connect(_cycle_room_level)
	cfg_row.add_child(_level_btn)
	_lobby_box.add_child(cfg_row)

	_players_list_box = VBoxContainer.new()
	_players_list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_players_list_box.add_theme_constant_override("separation", 5)
	_lobby_box.add_child(_players_list_box)

	_start_race_btn = Button.new()
	_start_race_btn.text = "▶  START MULTIPLAYER RACE!"
	UIThemeHelper.style_button(_start_race_btn, UIThemeHelper.COL_SUCCESS, Vector2(320, 58), 23, true)
	_start_race_btn.pressed.connect(func() -> void:
		_click()
		if MultiplayerManager != null:
			MultiplayerManager.host_start_multiplayer_race()
	)
	_lobby_box.add_child(_start_race_btn)


func _switch_transport_tab(online: bool) -> void:
	if MultiplayerManager != null and MultiplayerManager.is_multiplayer_active():
		_refresh_lobby_controls()
		return
	UIThemeHelper.style_button(_tab_online_btn, UIThemeHelper.COL_MULTIPLAYER if online else Color(0.20, 0.25, 0.34), Vector2(180, 46), 16)
	UIThemeHelper.style_button(_tab_lan_btn, UIThemeHelper.COL_MULTIPLAYER if not online else Color(0.20, 0.25, 0.34), Vector2(180, 46), 16)
	_online_box.visible = online
	_lan_box.visible = not online
	_lobby_box.visible = false
	if not online and MultiplayerManager != null:
		MultiplayerManager.start_lan_discovery()
		_status_lbl.text = "Connect friends to the same Wi-Fi or Mobile Hotspot!"
	elif online and MultiplayerManager != null:
		MultiplayerManager.stop_lan_discovery()
		_status_lbl.text = "Works across Dhaka, Barisal, or ANY 4G/5G/Wi-Fi network via Cloud Room Code!"


func _cycle_my_car() -> void:
	_click()
	if GameState == null or _vehicles.is_empty():
		return
	var cur_idx := 0
	for i in range(_vehicles.size()):
		if String(_vehicles[i]["id"]) == GameState.selected_vehicle_id:
			cur_idx = i
			break
	var nxt := (cur_idx + 1) % _vehicles.size()
	var vid := String(_vehicles[nxt]["id"])
	GameState.selected_vehicle_id = vid
	GameState.save_game()
	vehicle_preview_changed.emit(vid)
	if MultiplayerManager != null:
		MultiplayerManager.update_local_selection()
	_refresh_lobby_controls()


func _cycle_room_level() -> void:
	if MultiplayerManager == null or not MultiplayerManager.is_host or GameState == null:
		return
	_click()
	# Cycle smoothly across all 10 World Biome Maps (0..9) in Multiplayer Lobby!
	var cur_map := GameState.selected_level_index if GameState.selected_level_index < 10 else (GameState.selected_level_index - 100) % 10
	GameState.select_biome_map((cur_map + 1) % 10)
	MultiplayerManager.host_sync_room_settings(GameState.selected_level_index, GameState.selected_weather_override)
	_refresh_lobby_controls()


func _on_status_changed(txt: String, ok: bool) -> void:
	if _status_lbl != null:
		_status_lbl.text = txt
		_status_lbl.add_theme_color_override("font_color", UIThemeHelper.COL_SUCCESS if ok else UIThemeHelper.COL_ACCENT_GOLD)
	_refresh_lobby_controls()


func _on_lobby_updated(_players: Dictionary) -> void:
	_refresh_lobby_controls()


func _on_lan_rooms_updated(rooms: Array) -> void:
	for c in _lan_rooms_list.get_children():
		c.queue_free()
	for r in rooms:
		var ip := String(r.get("ip", ""))
		var btn := Button.new()
		btn.text = "JOIN %s's ROOM (%s) • %d/4 ▶" % [String(r.get("host", "Host")), String(r.get("lvl", "")), int(r.get("cnt", 1))]
		UIThemeHelper.style_button(btn, UIThemeHelper.COL_MULTIPLAYER, Vector2(280, 50), 17)
		btn.pressed.connect(func() -> void:
			_click()
			MultiplayerManager.join_lan_room(ip)
			_refresh_lobby_controls()
		)
		_lan_rooms_list.add_child(btn)


func _refresh_lobby_controls() -> void:
	if MultiplayerManager == null:
		return
	var active := MultiplayerManager.is_multiplayer_active()
	_tab_online_btn.get_parent().visible = not active
	if not active:
		_lobby_box.visible = false
		if not _lan_box.visible:
			_online_box.visible = true
		return

	_online_box.visible = false
	_lan_box.visible = false
	_lobby_box.visible = true

	if MultiplayerManager.active_mode == MultiplayerManager.Mode.ONLINE_RELAY:
		if MultiplayerManager.is_online_connected:
			_room_banner_lbl.text = "● LIVE CODE:  %s" % MultiplayerManager.room_code
			_room_banner_lbl.add_theme_color_override("font_color", UIThemeHelper.COL_SUCCESS)
		else:
			_room_banner_lbl.text = "CONNECTING ROOM %s..." % MultiplayerManager.room_code
			_room_banner_lbl.add_theme_color_override("font_color", UIThemeHelper.COL_ACCENT_GOLD)
	else:
		_room_banner_lbl.text = "● HOTSPOT IP:  %s" % MultiplayerManager.room_code
		_room_banner_lbl.add_theme_color_override("font_color", UIThemeHelper.COL_SUCCESS)

	if GameState != null:
		var vs := VehicleCatalog.get_vehicle_by_id(GameState.selected_vehicle_id)
		_car_btn.text = "CAR: %s" % String(vs["name"]).split(" ")[0].to_upper()
		var lv := LevelCatalog.get_level(GameState.selected_level_index)
		_level_btn.text = "%s" % String(lv["short_biome"]).to_upper()
		_level_btn.disabled = not MultiplayerManager.is_host

	for c in _players_list_box.get_children():
		c.queue_free()

	for uid in MultiplayerManager.players.keys():
		var p: Dictionary = MultiplayerManager.players[uid]
		var vs := VehicleCatalog.get_vehicle_by_id(String(p.get("vehicle_id", "sakib")))
		var badge := "[HOST]" if bool(p.get("is_host", false)) else "[READY]"
		var me_tag := " (YOU)" if uid == MultiplayerManager.local_uid else ""
		var row_lbl := UIThemeHelper.make_label(
			"%s  %s%s   —   %s" % [badge, String(p.get("name", "Racer")), me_tag, String(vs["name"])],
			17,
			UIThemeHelper.COL_ACCENT_GOLD if uid == MultiplayerManager.local_uid else Color.WHITE
		)
		_players_list_box.add_child(row_lbl)

	if MultiplayerManager.is_host:
		var ready_to_go := (MultiplayerManager.active_mode == MultiplayerManager.Mode.LAN_ENET) or MultiplayerManager.is_online_connected
		_start_race_btn.disabled = not ready_to_go
		_start_race_btn.text = ("▶  START RACE (%d RACER%s)" % [MultiplayerManager.players.size(), "S" if MultiplayerManager.players.size() != 1 else ""]) if ready_to_go else "CONNECTING TO CLOUD..."
	else:
		_start_race_btn.disabled = true
		_start_race_btn.text = "WAITING FOR HOST TO START..."


func _on_race_starting(_lvl_idx: int, _weather: String, _grid: Array) -> void:
	get_tree().change_scene_to_file("res://scenes/game_world.tscn")


func _click() -> void:
	if AudioManager != null:
		AudioManager.play_sfx("click", 1.0, -6.0)
