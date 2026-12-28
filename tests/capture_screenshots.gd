extends Node

# Automated v4.0.0 AAA Vulkan Mobile Visual QA Harness.
# Captures 9 crisp 1280x720 screenshots verifying:
# 1. Asphalt-Style Main Menu & Luxury Carbon Showroom
# 2. 11-Option Scrollable Graphics, Audio & Control Settings Menu
# 3. 10 Signature Racing Worlds & Free-Roam Selector
# 4. Tokyo Night City — Neon Skyscrapers, 3D Headlights, Moving Traffic & Nitro Motion Blur
# 5. Live First-Person 3D Cockpit View — Rotating 3D Steering Wheel & Real Dashboard Gauges
# 6. Tropical Island — Turquoise Fresnel Ocean Coastline, Curved Coconut Palms & Sandy Beach
# 7. Alpine Mountain Pass — Drivable Lighted 3D Mountain Tunnel & Snow Peaks
# 8. Dubai 6-Lane Super-Highway — Supertall Luxury Skyscrapers, Golden Sunset & Exotic Supercars
# 9. Snow Valley / Amazon Jungle — Drivable Frozen Glacial Lake or Rainforest Waterfall Bridge

const OUT_DIR := "res://builds/screenshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	GameState.update_setting("graphics_quality", "high")
	GameState.settings["show_fps"] = false
	await _capture_ui_and_settings()
	await _capture_aaa_worlds_and_cockpit()
	GameState.settings["show_fps"] = true
	GameState.save_game()
	print("VISUAL v4.0.0 QA SCREENSHOTS SAVED TO: ", ProjectSettings.globalize_path(OUT_DIR))
	get_tree().quit(0)


func _wait_frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var full_path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	img.save_png(full_path)
	print("Captured v4.0.0 screenshot: ", full_path)


func _capture_ui_and_settings() -> void:
	GameState.selected_vehicle_id = "sakib"
	GameState.select_campaign_stage(1)
	var menu_scene: PackedScene = load("res://scenes/main.tscn")
	var menu := menu_scene.instantiate()
	add_child(menu)
	menu._turntable.rotation.y = 0.44
	await _wait_frames(14)
	await _save_shot("v4_01_main_menu_showroom.png")

	# 11-Option Settings Menu
	menu._refresh_settings_ui()
	menu._show_section("settings")
	await _wait_frames(12)
	await _save_shot("v4_02_eleven_settings_menu.png")

	# 10 Distinct Signature World Maps & Free-Roam Selector
	menu._spawn_preview_vehicle("lamborghini")
	menu._rebuild_level_cards()
	menu._show_section("levels")
	await _wait_frames(12)
	await _save_shot("v4_03_ten_signature_maps.png")

	menu.queue_free()
	await _wait_frames(6)


func _capture_aaa_worlds_and_cockpit() -> void:
	# Shot 4: Tokyo Night City — Neon Skyscrapers, 3D Headlights, Moving Traffic & Nitro Flames!
	await _run_world_shot(2, "sakib", 0.14, 38, true, 0, 0.0, "v4_04_tokyo_night_neon_city.png")

	# Shot 5: Live First-Person 3D Cockpit View (Dubai Highway / Lamborghini Sterrato V10 steering into curve with live KM/H, RPM, Gear & Nitro!)
	await _run_world_shot(3, "lamborghini", 0.18, 40, true, 3, 0.45, "v4_05_live_3d_cockpit_view.png")

	# Shot 6: Tropical Island — Turquoise Fresnel Ocean Horizon, Sandy Beaches & Curved Coconut Palms!
	await _run_world_shot(1, "mclaren", 0.16, 36, true, 0, 0.0, "v4_06_tropical_island_ocean.png")

	# Shot 7: Alpine Mountain Pass — Approaching & Driving Inside 3D Lighted Mountain Tunnel!
	var alpine_lv := LevelCatalog.get_level(0)
	var tun_start := float((alpine_lv["tunnel_zones"][0] as Dictionary)["start"]) - 0.012
	await _run_world_shot(0, "porsche", tun_start, 28, false, 0, 0.0, "v4_07_alpine_lighted_tunnel.png")

	# Shot 8: Dubai 6-Lane Super-Highway — Supertall Glass Towers, Golden Sunset & Moving Traffic!
	await _run_world_shot(3, "bugatti", 0.24, 36, true, 4, 0.0, "v4_08_dubai_super_highway.png", false)

	# Shot 9: Amazon Jungle — Dense Multi-Canopy Rainforest, Suspension Bridge & Cascading Waterfall!
	var jungle_lv := LevelCatalog.get_level(4)
	var jb_start := float((jungle_lv["bridge_zones"][0] as Dictionary)["start"]) - 0.014
	await _run_world_shot(4, "rolls_royce", jb_start, 34, false, 0, 0.0, "v4_09_amazon_jungle_waterfall.png", false)

	# Shot 10: v4.3 Storm Volumetric Clouds, Triplanar Cliffs & Wet Glossy Paint (Alpine Pass in Storm!)
	await _run_world_shot(0, "sakib", 0.28, 34, true, 0, 0.0, "v43_10_alpine_storm_clouds.png", false, "storm")

	# Exact Reproduction & Verification of User Smartphone Report:
	# Titan Raptor R 4x4 (green pickup) on Map 4 • Dubai Highway • FREE ROAM right at 1572m across ALL 5 Camera Modes!
	await _capture_dubai_freeroam_1572m_all_5_cams()


func _capture_dubai_freeroam_1572m_all_5_cams() -> void:
	GameState.select_biome_map(3, true) # Map 4: Dubai Highway, FREE ROAM = true!
	GameState.selected_vehicle_id = "pickup" # Green Titan Raptor R 4x4 from user's screenshots
	GameState.selected_weather_override = "default"
	GameState.update_setting("camera_distance_preset", 0)

	var gw_scene: PackedScene = load("res://scenes/game_world.tscn")
	var gw: GameWorld = gw_scene.instantiate() as GameWorld
	add_child(gw)
	gw._countdown_remaining = 0.0
	gw.vehicle.controls_enabled = true
	gw.hud.qa_override_active = true
	for f in range(14):
		await get_tree().physics_frame

	# Place right at race_route_length (1572m — exact distance in user's Photo 1 & Photo 2!)
	var target_d := gw.terrain_builder.race_route_length - 12.0
	var st := gw.terrain_builder._get_station_at_dist(target_d)
	var s_pos: Vector3 = st["pos"]
	var s_fwd: Vector3 = st["fwd"]
	var s_left: Vector3 = st["left"]
	var s_up: Vector3 = s_fwd.cross(s_left).normalized()
	gw.vehicle.global_transform = Transform3D(Basis(s_left, s_up, s_fwd).orthonormalized(), Vector3(s_pos.x, float(st["deck_y"]) + 0.88, s_pos.z))
	gw._progress_hint_idx = gw.terrain_builder.find_exact_station_index(gw.vehicle.global_position)
	gw.vehicle.station_hint_idx = gw._progress_hint_idx

	gw.hud.qa_throttle = 0.85
	gw.hud.qa_nitro = 0.0
	for f in range(24):
		var p_info := gw.terrain_builder.get_progress_info(gw.vehicle.global_position, gw._progress_hint_idx)
		var look_st := gw.terrain_builder._get_station_at_dist(float(p_info["distance_m"]) + 16.0)
		var look_pos := Vector3(look_st["pos"].x, float(look_st["deck_y"]), look_st["pos"].z)
		var to_target: Vector3 = (look_pos - gw.vehicle.global_position).normalized()
		var left_err := to_target.dot(gw.vehicle.global_transform.basis.x.normalized())
		gw.hud.qa_steer = clampf(-left_err * 2.1, -1.0, 1.0)
		await get_tree().physics_frame

	# Dismiss initial map toast so top sky & road curvature are 100% clear
	gw.hud._toast_lbl.visible = false

	var cam_shots := [
		[0, "v41_cam0_chase_dubai_freeroam_1572m.png"],
		[1, "v41_cam1_close_dubai_freeroam_1572m.png"],
		[2, "v41_cam2_hood_dubai_freeroam_1572m.png"],
		[3, "v41_cam3_cockpit_dubai_freeroam_1572m.png"],
		[4, "v41_cam4_cinema_dubai_freeroam_1572m.png"],
	]
	for entry in cam_shots:
		var c_idx: int = int(entry[0])
		var f_name: String = String(entry[1])
		gw.chase_camera.set_preset_index(c_idx, true)
		gw.chase_camera.snap_immediately()
		for k in range(6):
			await get_tree().physics_frame
		await _wait_frames(3)
		await _save_shot(f_name)

	gw.queue_free()
	await _wait_frames(6)


func _run_world_shot(map_idx: int, vid: String, start_frac: float, drive_frames: int, fire_nitro: bool, cam_mode: int, extra_steer: float, out_name: String, free_roam: bool = false, weather_ov: String = "default") -> void:
	GameState.select_biome_map(map_idx, free_roam)
	GameState.selected_vehicle_id = vid
	GameState.selected_weather_override = weather_ov
	GameState.update_setting("camera_distance_preset", cam_mode)

	var gw_scene: PackedScene = load("res://scenes/game_world.tscn")
	var gw: GameWorld = gw_scene.instantiate() as GameWorld
	add_child(gw)
	gw._countdown_remaining = 0.0
	gw.vehicle.controls_enabled = true
	gw.hud.qa_override_active = true
	for f in range(16):
		await get_tree().physics_frame

	var st := gw.terrain_builder._get_station_at_dist(gw.terrain_builder.race_route_length * start_frac)
	var s_pos: Vector3 = st["pos"]
	var s_fwd: Vector3 = st["fwd"]
	var s_left: Vector3 = st["left"]
	var s_up: Vector3 = s_fwd.cross(s_left).normalized()
	var surf_y := float(st["deck_y"]) if int(st["bridge_zone_id"]) >= 0 else maxf(s_pos.y, float(st["water_surface_y"]) - 0.15)
	gw.vehicle.global_transform = Transform3D(Basis(s_left, s_up, s_fwd).orthonormalized(), Vector3(s_pos.x, surf_y + 0.88, s_pos.z))
	gw._progress_hint_idx = gw.terrain_builder.find_exact_station_index(gw.vehicle.global_position)
	gw.vehicle.station_hint_idx = gw._progress_hint_idx
	gw.chase_camera.set_preset_index(cam_mode, false)
	gw.chase_camera.snap_immediately()

	gw.hud.qa_throttle = 0.95
	gw.hud.qa_nitro = 1.0 if fire_nitro else 0.0

	for f in range(drive_frames):
		var p_info := gw.terrain_builder.get_progress_info(gw.vehicle.global_position, gw._progress_hint_idx)
		var look_st := gw.terrain_builder._get_station_at_dist(float(p_info["distance_m"]) + 15.0)
		var look_pos := Vector3(look_st["pos"].x, float(look_st["deck_y"]), look_st["pos"].z)
		var to_target: Vector3 = (look_pos - gw.vehicle.global_position).normalized()
		var left_err := to_target.dot(gw.vehicle.global_transform.basis.x.normalized())
		gw.hud.qa_steer = clampf(-left_err * 2.1 + (extra_steer if f > drive_frames - 10 else 0.0), -1.0, 1.0)
		await get_tree().physics_frame

	await _wait_frames(5)
	await _save_shot(out_name)

	gw.queue_free()
	await _wait_frames(6)
