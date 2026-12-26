extends Node

# Automated v2.0 Vulkan Mobile Visual QA Harness.
# Captures 1280x720 screenshots of:
# 1. Large-Font Main Menu with SAKIB God-Tier Hyper-4x4
# 2. Online Multiplayer Room-Code Lobby with Sakib, Nasrullah, and Mahir
# 3. 3D Garage showcasing NASRULLAH God-Tier Storm Commander
# 4. Emerald River Valley: SAKIB splashing through 3D Crystal River Ford
# 5. Sunset Waterfall Ridge: NASRULLAH, MAHIR, and SAKIB racing 3-wide past a 3D Cliff Waterfall!
# 6. Monsoon Storm Hollow: MAHIR powering through rain & deep flooded river rapids!

const OUT_DIR := "res://builds/screenshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _capture_menu_mp_and_garage()
	await _capture_river_and_multiplayer_race_views()
	print("VISUAL v2.0 QA SCREENSHOTS SAVED TO: ", ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full_path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	img.save_png(full_path)
	print("Captured v2.0 screenshot: ", full_path)


func _capture_menu_mp_and_garage() -> void:
	GameState.selected_vehicle_id = "sakib"
	GameState.selected_level_index = 0
	var menu_scene: PackedScene = load("res://scenes/main.tscn")
	var menu := menu_scene.instantiate()
	add_child(menu)
	await _wait_frames(16)
	await _save_shot("v2_01_main_menu_sakib.png")

	# Populate Online Multiplayer Lobby showcase with Sakib, Nasrullah, and Mahir!
	MultiplayerManager.active_mode = MultiplayerManager.Mode.ONLINE_RELAY
	MultiplayerManager.is_host = true
	MultiplayerManager.room_code = "K7M9X"
	MultiplayerManager.local_uid = "u_sakib"
	MultiplayerManager.players = {
		"u_sakib": {"uid": "u_sakib", "name": "Sakib", "vehicle_id": "sakib", "is_host": true, "ready": true},
		"u_nas": {"uid": "u_nas", "name": "Nasrullah", "vehicle_id": "nasrullah", "is_host": false, "ready": true},
		"u_mah": {"uid": "u_mah", "name": "Mahir", "vehicle_id": "mahir", "is_host": false, "ready": true},
	}
	menu._multiplayer_panel.on_opened()
	menu._multiplayer_panel._status_lbl.text = "ONLINE HOSTING • ROOM CODE: K7M9X (3/4 Friends Ready!)"
	menu._show_section("multiplayer")
	await _wait_frames(10)
	await _save_shot("v2_02_online_multiplayer_lobby.png")
	MultiplayerManager.active_mode = MultiplayerManager.Mode.NONE
	MultiplayerManager.players.clear()

	# 3D Garage showcasing NASRULLAH God-Tier Storm Commander
	menu._garage_panel._preview_idx = 0 # NASRULLAH
	menu._garage_panel.refresh()
	menu._spawn_preview_vehicle("nasrullah")
	menu._turntable.rotation.y = 0.35
	menu._show_section("garage")
	await _wait_frames(10)
	await _save_shot("v2_03_garage_nasrullah_god_tier.png")

	menu.queue_free()
	await _wait_frames(6)


func _capture_river_and_multiplayer_race_views() -> void:
	# Shot 4: SAKIB splashing through Emerald River Valley 3D River Ford!
	await _run_gameplay_shot(0, "sakib", 0.23, 55, false, "v2_04_sakib_river_crossing.png")

	# Shot 5: 3-Player Online Multiplayer Race (SAKIB, NASRULLAH, MAHIR) passing Sunset Cliff Waterfall!
	await _run_gameplay_shot(2, "sakib", 0.27, 50, true, "v2_05_multiplayer_sunset_waterfall.png")

	# Shot 6: MAHIR racing through Monsoon Thunderstorm rain & deep flooded river rapids!
	await _run_gameplay_shot(3, "mahir", 0.19, 55, false, "v2_06_mahir_monsoon_storm_river.png")


func _run_gameplay_shot(lvl_idx: int, vid: String, start_frac: float, drive_frames: int, with_mp_friends: bool, out_name: String) -> void:
	GameState.selected_level_index = lvl_idx
	GameState.selected_vehicle_id = vid
	GameState.set_player_name(vid.capitalize())

	if with_mp_friends:
		MultiplayerManager.active_mode = MultiplayerManager.Mode.ONLINE_RELAY
		MultiplayerManager.room_code = "K7M9X"
		MultiplayerManager.local_uid = "u_sakib"
		MultiplayerManager.players = {
			"u_sakib": {"uid": "u_sakib", "name": "Sakib", "vehicle_id": "sakib", "is_host": true, "progress": start_frac + 0.02},
			"u_nas": {"uid": "u_nas", "name": "Nasrullah", "vehicle_id": "nasrullah", "is_host": false, "progress": start_frac + 0.025},
			"u_mah": {"uid": "u_mah", "name": "Mahir", "vehicle_id": "mahir", "is_host": false, "progress": start_frac + 0.018},
		}

	var gw_scene: PackedScene = load("res://scenes/game_world.tscn")
	var gw: GameWorld = gw_scene.instantiate() as GameWorld
	add_child(gw)
	gw._countdown_remaining = 0.0
	gw.vehicle.controls_enabled = true
	for f in range(25):
		await get_tree().physics_frame

	var st := gw.terrain_builder._get_station_at_dist(gw.terrain_builder.total_road_length * start_frac)
	var s_pos: Vector3 = st["pos"]
	var s_fwd: Vector3 = st["fwd"]
	var s_left: Vector3 = st["left"]
	var s_up: Vector3 = s_fwd.cross(s_left).normalized()
	var base_y := maxf(s_pos.y, float(st["water_surface_y"]) - 0.15)
	gw.vehicle.global_transform = Transform3D(Basis(s_left, s_up, s_fwd).orthonormalized(), Vector3(s_pos.x, base_y + 0.90, s_pos.z))
	gw.chase_camera.snap_immediately()

	gw.hud.qa_override_active = true
	gw.hud.qa_throttle = 0.92
	for f in range(drive_frames):
		var p_info := gw.terrain_builder.get_progress_info(gw.vehicle.global_position, gw._progress_hint_idx)
		var look_st := gw.terrain_builder._get_station_at_dist(minf(gw.terrain_builder.total_road_length, float(p_info["distance_m"]) + 14.0))
		var look_pos: Vector3 = look_st["pos"]
		var to_target: Vector3 = (look_pos - gw.vehicle.global_position).normalized()
		var left_err := to_target.dot(gw.vehicle.global_transform.basis.x.normalized())
		gw.hud.qa_steer = clampf(-left_err * 2.2, -1.0, 1.0)

		if with_mp_friends:
			var cur_d := float(p_info["distance_m"])
			var st_nas := gw.terrain_builder._get_station_at_dist(cur_d + 9.5)
			var st_mah := gw.terrain_builder._get_station_at_dist(cur_d + 6.5)
			var nas_base: Vector3 = st_nas["pos"]
			var nas_left: Vector3 = st_nas["left"]
			var nas_fwd: Vector3 = st_nas["fwd"]
			var mah_base: Vector3 = st_mah["pos"]
			var mah_left: Vector3 = st_mah["left"]
			var mah_fwd: Vector3 = st_mah["fwd"]
			var nas_p: Vector3 = nas_base + nas_left * 3.4 + Vector3(0, 0.55, 0)
			var mah_p: Vector3 = mah_base - mah_left * 3.6 + Vector3(0, 0.55, 0)
			var nas_rot := Basis(nas_left, nas_fwd.cross(nas_left).normalized(), nas_fwd).get_euler()
			var mah_rot := Basis(mah_left, mah_fwd.cross(mah_left).normalized(), mah_fwd).get_euler()
			if gw.remote_avatars.has("u_nas"):
				(gw.remote_avatars["u_nas"] as RemoteRacerAvatar).apply_network_state({
					"px": nas_p.x, "py": maxf(nas_p.y, float(st_nas["water_surface_y"]) + 0.35), "pz": nas_p.z,
					"rx": nas_rot.x, "ry": nas_rot.y, "rz": nas_rot.z, "spd": 16.0, "wt": 1 if int(st_nas["water_zone_id"]) >= 0 else 0
				})
			if gw.remote_avatars.has("u_mah"):
				(gw.remote_avatars["u_mah"] as RemoteRacerAvatar).apply_network_state({
					"px": mah_p.x, "py": maxf(mah_p.y, float(st_mah["water_surface_y"]) + 0.35), "pz": mah_p.z,
					"rx": mah_rot.x, "ry": mah_rot.y, "rz": mah_rot.z, "spd": 15.5, "wt": 1 if int(st_mah["water_zone_id"]) >= 0 else 0
				})
		await get_tree().physics_frame

	await _wait_frames(5)
	await _save_shot(out_name)

	MultiplayerManager.active_mode = MultiplayerManager.Mode.NONE
	MultiplayerManager.players.clear()
	gw.queue_free()
	await _wait_frames(6)
