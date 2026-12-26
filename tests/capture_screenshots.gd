extends Node

# Automated v3.0 Vulkan Mobile Visual QA Harness.
# Captures 1280x720 screenshots verifying Montserrat typography, 100-Level Campaign,
# 12-Car Exotic Dealership, WSS Cloud Lobby, 3D Suspension Bridges, 3D Nitro Flames, and Cube-Free Water!

const OUT_DIR := "res://builds/screenshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await _capture_menus_campaign_and_dealership()
	await _capture_bridges_nitro_water_and_multiplayer()
	print("VISUAL v3.0 QA SCREENSHOTS SAVED TO: ", ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full_path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	img.save_png(full_path)
	print("Captured v3.0 screenshot: ", full_path)


func _capture_menus_campaign_and_dealership() -> void:
	GameState.selected_vehicle_id = "sakib"
	GameState.select_campaign_stage(1)
	var menu_scene: PackedScene = load("res://scenes/main.tscn")
	var menu := menu_scene.instantiate()
	add_child(menu)
	menu._turntable.rotation.y = 0.42
	await _wait_frames(14)
	await _save_shot("v3_01_main_menu_montserrat.png")

	# 1-to-100 Campaign Hub
	menu._active_campaign_chapter = 0
	menu._rebuild_campaign_hub()
	menu._show_section("campaign")
	await _wait_frames(10)
	await _save_shot("v3_02_campaign_100_levels.png")

	# 12-Car Exotic & Luxury Dealership showcasing Lamborghini Sterrato V10
	menu._garage_panel._preview_idx = 3 # Lamborghini Sterrato V10
	menu._garage_panel.refresh()
	menu._spawn_preview_vehicle("lamborghini")
	menu._turntable.rotation.y = 0.52
	menu._show_section("garage")
	await _wait_frames(10)
	await _save_shot("v3_03_luxury_dealership_lamborghini.png")

	# Dhaka <-> Barisal WSS Cloud Multiplayer Lobby
	MultiplayerManager.active_mode = MultiplayerManager.Mode.ONLINE_RELAY
	MultiplayerManager.is_online_connected = true
	MultiplayerManager.is_host = true
	MultiplayerManager.room_code = "E7K9M"
	MultiplayerManager.local_uid = "u_sakib"
	MultiplayerManager.players = {
		"u_sakib": {"uid": "u_sakib", "name": "Sakib", "vehicle_id": "sakib", "is_host": true, "ready": true},
		"u_nas": {"uid": "u_nas", "name": "Nasrullah", "vehicle_id": "nasrullah", "is_host": false, "ready": true},
		"u_mah": {"uid": "u_mah", "name": "Mahir", "vehicle_id": "mahir", "is_host": false, "ready": true},
	}
	menu._spawn_preview_vehicle("sakib")
	menu._multiplayer_panel.on_opened()
	menu._multiplayer_panel._status_lbl.text = "LIVE HOSTING • CODE: E7K9M • Asia-Global Cloud (EMQX WSS)"
	menu._show_section("multiplayer")
	await _wait_frames(10)
	await _save_shot("v3_04_dhaka_barisal_cloud_lobby.png")

	MultiplayerManager.active_mode = MultiplayerManager.Mode.NONE
	MultiplayerManager.is_online_connected = false
	MultiplayerManager.players.clear()
	menu.queue_free()
	await _wait_frames(6)


func _capture_bridges_nitro_water_and_multiplayer() -> void:
	# Shot 5: Lamborghini Sterrato firing 3D Blue Nitro Flames across a towering 3D Suspension Bridge in Red-Rock Desert Oasis!
	var map_oasis := LevelCatalog.get_level(1)
	var b0_start := float((map_oasis["bridge_zones"][0] as Dictionary)["start"]) - 0.015
	await _run_gameplay_shot(1, "lamborghini", b0_start, 36, true, false, "v3_05_bridge_and_nitro_boost.png")

	# Shot 6: Rolls-Royce Cullinan V12 splashing through Crystal River Water with Circular 3D Wake Ring & Soft Mist (ZERO cubes!)
	var map_emerald := LevelCatalog.get_level(0)
	var w0_start := float((map_emerald["water_zones"][0] as Dictionary)["start"]) + 0.005
	await _run_gameplay_shot(0, "rolls_royce", w0_start, 38, false, false, "v3_06_cube_free_river_wake.png")

	# Shot 7: 3-Player Online Multiplayer Race (Sakib, Nasrullah, Mahir) firing Nitro across Sakura Highland Pass Bridge!
	var map_sakura := LevelCatalog.get_level(2)
	var sb_start := float((map_sakura["bridge_zones"][0] as Dictionary)["start"]) - 0.012
	await _run_gameplay_shot(2, "sakib", sb_start, 34, true, true, "v3_07_sakura_multiplayer_nitro_race.png")


func _run_gameplay_shot(stage_id: int, vid: String, start_frac: float, drive_frames: int, fire_nitro: bool, with_mp_friends: bool, out_name: String) -> void:
	GameState.selected_level_index = stage_id
	GameState.play_mode = "freerace"
	GameState.selected_vehicle_id = vid

	if with_mp_friends:
		MultiplayerManager.active_mode = MultiplayerManager.Mode.ONLINE_RELAY
		MultiplayerManager.is_online_connected = true
		MultiplayerManager.room_code = "E7K9M"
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
	for f in range(18):
		await get_tree().physics_frame

	var st := gw.terrain_builder._get_station_at_dist(gw.terrain_builder.total_road_length * start_frac)
	var s_pos: Vector3 = st["pos"]
	var s_fwd: Vector3 = st["fwd"]
	var s_left: Vector3 = st["left"]
	var s_up: Vector3 = s_fwd.cross(s_left).normalized()
	var surf_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else maxf(s_pos.y, float(st["water_surface_y"]) - 0.15)
	gw.vehicle.global_transform = Transform3D(Basis(s_left, s_up, s_fwd).orthonormalized(), Vector3(s_pos.x, surf_y + 0.88, s_pos.z))
	gw._progress_hint_idx = gw.terrain_builder.find_exact_station_index(gw.vehicle.global_position)
	gw.vehicle.station_hint_idx = gw._progress_hint_idx
	gw.chase_camera.snap_immediately()

	gw.hud.qa_override_active = true
	gw.hud.qa_throttle = 0.95
	gw.hud.qa_nitro = 1.0 if fire_nitro else 0.0

	for f in range(drive_frames):
		var p_info := gw.terrain_builder.get_progress_info(gw.vehicle.global_position, gw._progress_hint_idx)
		var look_st := gw.terrain_builder._get_station_at_dist(minf(gw.terrain_builder.total_road_length, float(p_info["distance_m"]) + 14.0))
		var look_pos := Vector3(look_st["pos"].x, float(look_st["deck_y"]), look_st["pos"].z)
		var to_target: Vector3 = (look_pos - gw.vehicle.global_position).normalized()
		var left_err := to_target.dot(gw.vehicle.global_transform.basis.x.normalized())
		gw.hud.qa_steer = clampf(-left_err * 2.2, -1.0, 1.0)

		if with_mp_friends:
			var cur_d := float(p_info["distance_m"])
			var st_nas := gw.terrain_builder._get_station_at_dist(cur_d + 9.0)
			var st_mah := gw.terrain_builder._get_station_at_dist(cur_d + 6.0)
			var nas_y := float(st_nas["deck_y"]) if int(st_nas["bridge_zone_id"]) >= 0 else float(st_nas["pos"].y)
			var mah_y := float(st_mah["deck_y"]) if int(st_mah["bridge_zone_id"]) >= 0 else float(st_mah["pos"].y)
			var nas_p: Vector3 = Vector3(st_nas["pos"].x, nas_y + 0.54, st_nas["pos"].z) + (st_nas["left"] as Vector3) * 2.8
			var mah_p: Vector3 = Vector3(st_mah["pos"].x, mah_y + 0.52, st_mah["pos"].z) - (st_mah["left"] as Vector3) * 2.9
			var nas_fwd: Vector3 = st_nas["fwd"]; var nas_left: Vector3 = st_nas["left"]
			var mah_fwd: Vector3 = st_mah["fwd"]; var mah_left: Vector3 = st_mah["left"]
			var nas_rot := Basis(nas_left, nas_fwd.cross(nas_left).normalized(), nas_fwd).get_euler()
			var mah_rot := Basis(mah_left, mah_fwd.cross(mah_left).normalized(), mah_fwd).get_euler()
			if gw.remote_avatars.has("u_nas"):
				(gw.remote_avatars["u_nas"] as RemoteRacerAvatar).apply_network_state({
					"px": nas_p.x, "py": nas_p.y, "pz": nas_p.z,
					"rx": nas_rot.x, "ry": nas_rot.y, "rz": nas_rot.z, "spd": 22.0, "nt": 1, "wt": 0
				})
			if gw.remote_avatars.has("u_mah"):
				(gw.remote_avatars["u_mah"] as RemoteRacerAvatar).apply_network_state({
					"px": mah_p.x, "py": mah_p.y, "pz": mah_p.z,
					"rx": mah_rot.x, "ry": mah_rot.y, "rz": mah_rot.z, "spd": 21.5, "nt": 1, "wt": 0
				})
		await get_tree().physics_frame

	await _wait_frames(5)
	await _save_shot(out_name)

	MultiplayerManager.active_mode = MultiplayerManager.Mode.NONE
	MultiplayerManager.is_online_connected = false
	MultiplayerManager.players.clear()
	gw.queue_free()
	await _wait_frames(6)
